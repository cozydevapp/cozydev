/// What cozydev could not use of the config, said in a sheet.
public struct ConfigTrouble {
    private var last: [String] = []

    public init() {}

    /// The lines to put in a sheet, or nil.
    public mutating func toSay(_ lines: [String], sheets: Bool) -> [String]? {
        guard sheets else { return nil }
        defer { last = lines }
        return lines.isEmpty || lines == last ? nil : lines
    }
}
