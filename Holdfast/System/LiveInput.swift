import Foundation

/// Where the fingers are right now, for the setup window.
/// It is an object of its own so a moving finger only redraws the dots and not the whole window.
@MainActor
final class FingerFeed: ObservableObject {
    @Published private(set) var contacts: [Contact] = []

    func show(_ new: [Contact]) {
        // A resting finger still trembles a little. That is not worth a redraw.
        if new.count == contacts.count, zip(new, contacts).allSatisfy({ $0.id == $1.id && $0.at.distance(to: $1.at) < 0.2 }) { return }
        contacts = new
    }
}

/// The line being drawn while a shape is taught or practised.
@MainActor
final class LiveInk: ObservableObject {
    @Published var points: [Pt] = []
}
