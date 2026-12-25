import DeviceActivity
import ForceCore

/// iOS runs this at the start of the day and at each set time, whether or not Force is open.
final class Monitor: DeviceActivityMonitor
{
    override func intervalDidStart(for activity: DeviceActivityName)
    {
        super.intervalDidStart(for: activity)
        Shield.match(try? Store(folder: Shield.folder))
    }
}
