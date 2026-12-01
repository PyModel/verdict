enum RuntimeFormat {
    static func milliseconds(_ duration: Duration) -> String {
        let components = duration.components
        let ms = Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
        return "\(Int(ms.rounded())) ms"
    }
}
