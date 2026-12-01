/// The counter in the search bar: the selected match and how many there are,
/// as Ghostty's own search bar shows them.
public enum SearchCounter {
    /// `selected` is Ghostty's index of the selected match, from 0; nil when
    /// none is selected. `total` is nil while Ghostty is still counting.
    /// Empty when neither is known.
    public static func text(selected: Int?, total: Int?) -> String {
        let totalText = total.map(String.init) ?? "?"
        if let selected { return "\(selected + 1)/\(totalText)" }
        if let total { return "-/\(total)" }
        return ""
    }
}
