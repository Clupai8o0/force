const app = "com.clupai.force.engine";
const stores = ["https://api.storekit.apple.com", "https://api.storekit-sandbox.apple.com"];
const utf8 = new TextEncoder();

function base64url(bytes)
{
    return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

async function authorization(env, now)
{
    for (const name of ["APPLE_KEY", "APPLE_KEY_ID", "APPLE_ISSUER"]) {
        if (typeof env[name] !== "string" || !env[name].trim()) {
            throw new Error("auth");
        }
    }
    const pem = env.APPLE_KEY.replaceAll("\\n", "\n").trim();
    const match = /^-----BEGIN PRIVATE KEY-----\s+([A-Za-z0-9+/=\s]+)\s+-----END PRIVATE KEY-----$/.exec(pem);
    if (!match) {
        throw new Error("auth");
    }
    const key = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(match[1].replaceAll(/\s/g, "")), char => char.charCodeAt(0)),
        { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
    const iat = Math.floor(now / 1000);
    const header = base64url(utf8.encode(JSON.stringify({ alg: "ES256", kid: env.APPLE_KEY_ID, typ: "JWT" })));
    const payload = base64url(utf8.encode(JSON.stringify({ iss: env.APPLE_ISSUER, iat, exp: iat + 300, aud: "appstoreconnect-v1", bid: app })));
    const signed = `${header}.${payload}`;
    const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, utf8.encode(signed));
    return `Bearer ${signed}.${base64url(new Uint8Array(signature))}`;
}

// Apple's words for a number it doesn't know or can't read. Its other 404s mean try again.
const unknown = [4000006, 4000008, 4040001, 4040005, 4040010];

function fault(why)
{
    console.error(`apple: ${why}`);
    return { why: "down" };
}

async function request(env, store, path, now, body)
{
    let auth;
    try {
        auth = await authorization(env, now);
    } catch {
        return fault("auth");
    }
    const signal = AbortSignal.timeout(10000);
    let aborted;
    const timeout = new Promise((resolve, reject) => {
        aborted = () => { reject(new Error("down")); };
        signal.addEventListener("abort", aborted, { once: true });
    });
    try {
        return await Promise.race([timeout, (async () => {
            let response;
            try {
                response = await (env.fetch ?? ((...args) => globalThis.fetch(...args)))(store + path, {
                    method: body ? "PUT" : "GET",
                    headers: { authorization: auth, ...(body ? { "content-type": "application/json" } : {}) },
                    ...(body ? { body: JSON.stringify(body) } : {}),
                    redirect: "manual", signal
                });
            } catch {
                throw new Error("down");
            }
            if ((response?.status === 404 || response?.status === 400) && !body) {
                const code = await response.json().then(value => value?.errorCode, () => null);
                if (unknown.includes(code)) {
                    return { why: "none" };
                }
            }
            if (response?.status === 401) {
                return { ...fault("auth"), shut: true };
            }
            if (response?.status !== 200) {
                throw new Error(response?.status === 429 ? "limit" : "down");
            }
            if (body) {
                return {};
            }
            try {
                return { value: await response.json() };
            } catch (error) {
                throw new Error(signal.aborted || error?.name === "AbortError" || error?.name === "TimeoutError" ? "down" : "bad");
            }
        })()]);
    } catch (error) {
        return fault(["limit", "bad"].includes(error?.message) ? error.message : "down");
    } finally {
        signal.removeEventListener("abort", aborted);
    }
}

function transaction(signed, product)
{
    if (typeof signed !== "string" || !/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(signed)) {
        throw new Error("bad");
    }
    const middle = signed.split(".")[1].replaceAll("-", "+").replaceAll("_", "/");
    const value = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(Uint8Array.from(atob(middle), char => char.charCodeAt(0))));
    if (!value || typeof value !== "object" || Array.isArray(value)
        || !["transactionId", "originalTransactionId"].every(name => typeof value[name] === "string" && /^\d+$/.test(value[name]))
        || !["bundleId", "productId", "type", "environment"].every(name => typeof value[name] === "string")
        || (value.appAccountToken && (typeof value.appAccountToken !== "string"
            || !/^[\da-f]{8}-[\da-f]{4}-[\da-f]{4}-[\da-f]{4}-[\da-f]{12}$/i.test(value.appAccountToken)))
        || (product === "month" && (!Number.isSafeInteger(value.expiresDate) || value.expiresDate < 0))
        || (value.revocationDate !== undefined && (!Number.isSafeInteger(value.revocationDate) || value.revocationDate < 0))
        || ((product === "pack" || value.quantity !== undefined) && (!Number.isSafeInteger(value.quantity) || value.quantity < 1))) {
        throw new Error("bad");
    }
    return value;
}

export async function purchase(product, number, buyer, env, now, tester)
{
    const path = product === "month" ? `/inApps/v1/subscriptions/${number}` : `/inApps/v1/transactions/${number}`;
    let store = 0;
    let answer = await request(env, stores[store], path, now);
    if ((answer.why === "none" || answer.shut) && tester) {
        const shut = answer.shut;
        store = 1;
        answer = await request(env, stores[store], path, now);
        if (shut && answer.why === "none") {
            return { why: "down" };
        }
    }
    if (answer.why) {
        return answer;
    }
    let rows;
    const environment = store === 0 ? "Production" : "Sandbox";
    try {
        const value = answer.value;
        if (product === "pack") {
            rows = [{ value: transaction(value?.signedTransactionInfo, product) }];
        } else {
            if (!value || typeof value.environment !== "string" || typeof value.bundleId !== "string" || !Array.isArray(value.data)) {
                throw new Error("bad");
            }
            rows = [];
            for (const group of value.data) {
                if (typeof group?.subscriptionGroupIdentifier !== "string" || !Array.isArray(group.lastTransactions)) {
                    throw new Error("bad");
                }
                for (const row of group.lastTransactions) {
                    if (typeof row?.originalTransactionId !== "string" || !/^\d+$/.test(row.originalTransactionId)
                        || !Number.isInteger(row.status) || row.status < 1 || row.status > 5 || typeof row.signedRenewalInfo !== "string") {
                        throw new Error("bad");
                    }
                    const decoded = transaction(row.signedTransactionInfo, product);
                    if (decoded.originalTransactionId !== row.originalTransactionId) {
                        throw new Error("bad");
                    }
                    rows.push({ value: decoded, status: row.status });
                }
            }
            if (value.bundleId !== app || value.environment !== environment) {
                return { why: "none" };
            }
        }
    } catch {
        return fault("bad");
    }
    rows = rows.filter(row => row.value.bundleId === app && row.value.productId === `${app}.${product}`
        && row.value.type === (product === "month" ? "Auto-Renewable Subscription" : "Consumable")
        && row.value.environment === environment && (product === "month" || row.value.transactionId === number));
    rows.sort((a, b) => (b.value.expiresDate ?? 0) - (a.value.expiresDate ?? 0));
    if (!rows.length) {
        return { why: "none" };
    }
    const { value, status } = rows[0];
    if (value.appAccountToken && value.appAccountToken.toLowerCase() !== buyer) {
        return { why: "other" };
    }
    if (value.revocationDate !== undefined || (product === "month" && (status !== 1 || value.expiresDate <= now))) {
        return { why: "over" };
    }
    if (!value.appAccountToken) {
        const marked = await request(env, stores[store], `/inApps/v1/transactions/${value.originalTransactionId}/appAccountToken`, now, { appAccountToken: buyer });
        if (marked.why) {
            return marked;
        }
    }
    return value;
}
