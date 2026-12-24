import SwiftUI
import Testing
import UIKit
@testable import Lumen

/// Adding a habit from start to finish on the real screens, by pressing and typing.
@MainActor
@Suite(.serialized)
struct AddingAHabitTests {
    private static let unit = "Glasses, minutes"
    private static let unitProblem = HabitFormProblem.unit.message

    /// The end of a scroll view fades over its last 20 points, so clear means above that.
    private func isClear(_ element: Hosted.Element?, of button: Hosted.Element?, below top: CGFloat = 0) -> Bool {
        guard let element, let button else { return false }
        return element.frame.maxY <= button.frame.minY - 20 && element.frame.minY >= top
    }

    @Test(arguments: [CGSize(width: 393, height: 852), CGSize(width: 375, height: 667)])
    func aMissingUnitIsShownFocusedAndExplained(size: CGSize) async throws {
        let model = HabitFormViewModel(mode: .create, repository: Stage.repository([Stage.habit()]), time: Stage.time)
        let form = try Hosted(HabitFormSheet(model: model, onDismissed: {}), size: size)
        defer { form.close() }
        try #require(await eventually { form.button("Add habit") != nil })
        try await Task.sleep(for: .milliseconds(600))
        model.edit { $0.name = "Drink water" }

        try await form.press("Reaching a number")
        #expect(await eventually { isClear(form.element("Amount"), of: form.button("Add habit")) },
                "\(String(describing: form.element("Amount")?.frame)) and \(String(describing: form.button("Add habit")?.frame))")

        try await form.press("Add habit")
        let hasSettled = await eventually {
            let (field, note, button) = (form.element(Self.unit), form.element(Self.unitProblem), form.button("Add habit"))
            guard let field, let note else { return false }
            return isClear(field, of: button, below: 60) && isClear(note, of: button) && note.frame.minY >= field.frame.maxY
                && abs(note.frame.minX - field.frame.minX) < 2
        }
        #expect(hasSettled, "\(form.elements.map { "\($0.label) \($0.frame)" })")

        // The unit can be typed straight away, and typing it settles the matter.
        try await form.type("glasses")
        #expect(await eventually { model.state.value?.unit == "glasses" && form.element(Self.unitProblem) == nil })
        #expect(await model.save())
    }

    @Test func aNewHabitIsBroughtToTheMiddle() async throws {
        let repository = Stage.repository(["Read", "Run", "Walk"].map { Stage.habit($0) })
        let app = AppEnvironment(repository: repository, time: Stage.time)
        (app.router.tab, app.router.sheet) = (.settings, .create)
        let screen = try Hosted(RootView(app: app))
        defer { screen.close() }

        // Refused for want of a name, which hands the name the keyboard.
        try await screen.press("Add habit")
        #expect(await eventually { screen.element(HabitFormProblem.name.message) != nil })
        try await screen.type("Floss")
        #expect(await eventually { screen.element(HabitFormProblem.name.message) == nil })
        try await screen.press("Add habit")

        #expect(await eventually { app.router.sheet == nil && app.router.tab == .home })
        #expect(await eventually { screen.button("Floss") != nil }, "\(screen.labels)")
        #expect(screen.button("Read") == nil, "still on the first habit")
        #expect(app.router.homeFocus == nil)
    }

    @Test func aNewHabitThatRestsTodayIsShownInTheList() async throws {
        let repository = Stage.repository(["Read", "Run"].map { Stage.habit($0) })
        let app = AppEnvironment(repository: repository, time: Stage.time)
        let screen = try Hosted(RootView(app: app))
        defer { screen.close() }
        #expect(await eventually { screen.button("Read") != nil })
        // Today is a Thursday.
        let habit = Stage.habit("Water the ferns", .weekdays([.monday]), since: 0)
        try await repository.add(habit)
        app.router.welcome(habit.id)
        #expect(await eventually { app.router.isHomeList && screen.button("Water the ferns") != nil }, "\(screen.labels)")
        #expect(app.router.homeFocus == nil)
    }
}
