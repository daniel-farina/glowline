import AppKit

if let i = CommandLine.arguments.firstIndex(of: "--render-charts"), CommandLine.arguments.count > i + 1 {
    let n = MainActor.assumeIsolated { ChartPreview.render(to: CommandLine.arguments[i + 1]) }
    print("rendered \(n) charts")
    exit(n > 0 ? 0 : 1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller()
app.delegate = controller
app.run()
