/// The records that come with the app.
///
/// To add one, write another `Album` like those beside this file and put it in this list.
enum Catalogue {
    static let albums: [Album] = [lowWater, smallFires, lamplit, longField, nightFerry, winterKitchen, twoRivers, weatherInside]

    /// The record that stands for the app itself, in empty screens, messages and the icon.
    static let mascot = smallFires
}
