import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";

export function database()
{
    const db = new DatabaseSync(":memory:");
    db.exec(readFileSync(new URL("./schema.sql", import.meta.url), "utf8"));
    const executions = new WeakMap();

    function prepare(sql, values = [])
    {
        function execute(first = false)
        {
            try {
                const statement = db.prepare(sql);
                const rows = statement.columns().length > 0 ? statement.all(...values) : null;
                const changes = rows === null ? Number(statement.run(...values).changes)
                    : /^\s*(INSERT|UPDATE|DELETE)\b/i.test(sql) ? db.prepare("SELECT changes() AS n").get().n : 0;
                const results = (rows ?? []).map(row => ({ ...row }));
                return first ? results[0] ?? null : { success: true, results, meta: { changes } };
            } catch {
                throw new Error("database: down");
            }
        }

        const prepared = {
            bind(...bound) { return prepare(sql, bound); },
            async first() { return execute(true); },
            async run() { return execute(); },
            async all() { return execute(); }
        };
        executions.set(prepared, execute);
        return prepared;
    }

    return {
        prepare,
        async batch(statements) {
            db.exec("BEGIN");
            try {
                const results = [];
                for (const statement of statements) {
                    results.push(executions.get(statement)());
                }
                db.exec("COMMIT");
                return results;
            } catch {
                db.exec("ROLLBACK");
                throw new Error("database: down");
            }
        },
        close() { db.close(); }
    };
}
