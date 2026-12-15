import Foundation
import Darwin

private var stopping: sig_atomic_t = 0

@main enum Terminal {
    static func main() {
        let args = CommandLine.arguments
        guard args.count == 1 || args.count == 3 else {
            print("Use wheel-dpi to inspect, or wheel-dpi 800 1600 to cycle.")
            exit(2)
        }
        let mouse = Mouse()
        var restore: Int?
        var failed = false
        do {
            let values = try mouse.connect()
            let original = try mouse.read()
            print("Pebble M350s · \(original) DPI\nAvailable: \(values)")
            guard args.count == 3 else { mouse.close(); return }
            guard let a = Int(args[1]), let b = Int(args[2]), a != b,
                  values.contains(a), values.contains(b), values.contains(original) else {
                throw Failure("Choose two different supported values. Original DPI must also be supported.")
            }
            for sig in [SIGINT,SIGTERM,SIGHUP] { signal(sig) { _ in stopping = 1 } }
            var cycle = Cycle(a:a,b:b,current:original)
            var removed = false
            mouse.disconnected = { removed = true }
            mouse.wheel = { cycle.wheel($0) }
            print("Cycling enabled. Press Control-C to restore \(original) DPI.")
            var verified = 0
            while stopping == 0 {
                if removed { throw Failure("Mouse disconnected.") }
                guard let target = cycle.next() else {
                    CFRunLoopRunInMode(.defaultMode,0.05,true)
                    continue
                }
                restore = original
                try mouse.write(target)
                if verified < 2, try mouse.read() != target { throw Failure("DPI change failed.") }
                verified += 1
                cycle.current = target
                print("\(target) DPI")
            }
        } catch { print(error.localizedDescription); failed = true }
        if let original = restore {
            do {
                try mouse.write(original)
                guard try mouse.read() == original else { throw Failure("Readback failed.") }
                print("Restored \(original) DPI.")
            } catch { print("Check mouse settings. Could not verify restoration to \(original) DPI."); failed = true }
        }
        mouse.close()
        if failed { exit(1) }
    }
}
