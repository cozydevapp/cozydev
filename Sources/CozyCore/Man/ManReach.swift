import Foundation

/// The heights his drawn frames are made for, in scene pixels over the floor his feet stand on. A theme draws its
/// rail and its table to these and says so in `spots`, and the reader refuses a theme whose heights are others.
public enum ManReach {
    /// The railing he leans on to drink his tea.
    public static let teaRail = 6
    /// The railing he gazes at the stars from.
    public static let starRail = 8
    /// The table his mug and the pot stand on.
    public static let teaTable = 10
}
