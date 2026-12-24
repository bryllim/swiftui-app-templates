import SwiftUI

/// The forms that open in a sheet. Each has its own loading shape and its own words for when the
/// thing it edits has been removed or could not be read.
enum FormKind: CaseIterable {
    case entry, category, bill, goal, savings, plan

    var goneTitle: String {
        switch self {
        case .entry: "That entry is gone"
        case .category: "That category is gone"
        case .bill: "That bill is gone"
        case .goal, .savings: "That goal is gone"
        case .plan: "That plan is gone"
        }
    }

    var goneMessage: String {
        switch self {
        case .entry: "It was deleted before this opened. What is left already leaves it out."
        case .category: "It was removed before this opened. What was in it is now under Everything else."
        case .bill: "It was removed before this opened, so nothing is kept back for it now. Past payments are still in Activity."
        case .goal: "It was removed before this opened. Your actual money hasn't moved."
        case .savings: "It was removed before this opened, so there is nothing to add to. You can start another in Budgets."
        case .plan: "It was removed before this opened. You can set a new one from Home."
        }
    }

    func failedTitle(isNew: Bool) -> String {
        switch self {
        case .entry: isNew ? "Couldn't start an entry" : "Couldn't open this entry"
        case .category: isNew ? "Couldn't start a category" : "Couldn't open this category"
        case .bill: isNew ? "Couldn't start a bill" : "Couldn't open this bill"
        case .goal: isNew ? "Couldn't start a goal" : "Couldn't open this goal"
        case .savings: "Couldn't open this goal"
        case .plan: "Couldn't open the plan"
        }
    }
}

/// A form before its ledger arrives. Built from the same text styles and spacing as the real one, so
/// nothing jumps when it is replaced.
struct FormSkeleton: View {
    let form: FormKind
    var isNew = false
    @Environment(\.isShortSheet) private var isShort

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) { fields }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.edge)
                .padding(.bottom, 10)
            if hasPad { pad }
            SkeletonBlock(height: 52, radius: 26).padding(.horizontal, Space.edge).padding(.top, hasPad ? 10 : 14).padding(.bottom, 8)
            // Where the plain second button will be.
            if form == .savings { line("Take some out", .label).frame(maxWidth: .infinity, minHeight: 48) }
        }
        .skeleton()
    }

    /// Goals and existing categories open to be read, with nothing to type yet.
    private var hasPad: Bool { form != .savings && (form != .category || isNew) }

    @ViewBuilder
    private var fields: some View {
        switch form {
        case .entry:
            choices(["Spent", "Refund", "Income"])
            figure(150).padding(.top, 38)
            line("Leaves $29.05 for today", .body).frame(minHeight: Space.target).padding(.top, 10)
            icons.padding(.top, 26)
            field("Note", hasIcon: false)
        case .category where isNew:
            field("Name")
            line("Limit for May", .label).padding(.top, 28)
            figure(150).padding(.top, 14)
            line("Leave it at zero to just keep count.", .body).padding(.top, 14)
            icons.padding(.top, 22)
        case .category:
            line("Left in May", .label).padding(.top, 18)
            figure(230).padding(.top, 14)
            line("$334.75 of $440.00 spent.", .body).padding(.top, 14)
            line("April came to $478.89.", .body)
            Rectangle().fill(Palette.skeleton).frame(height: 1).frame(height: 44).padding(.top, 34)
            SkeletonRows(count: 3, hasIcons: false).padding(.top, 44)
        case .bill:
            field("Name, such as Rent")
            figure(150).padding(.top, 34)
            line("Due on day 24 of each month.", .body).padding(.top, 16)
            Rectangle().fill(Palette.skeleton).frame(height: 1).frame(height: Space.target).padding(.top, 10)
            HStack {
                line("Paid for May", .label)
                Spacer()
                SkeletonBlock(width: 50, height: 30, radius: 15)
            }
            .frame(minHeight: Space.target)
            .padding(.top, 14)
        case .goal:
            field("What it's for")
            figure(150).padding(.top, 34)
            line("How much it takes altogether.", .body).padding(.top, 16).padding(.bottom, 18)
        case .savings:
            VStack(spacing: 0) {
                Circle().fill(Palette.skeleton).frame(width: 236, height: 236).padding(.top, 14)
                figure(210).padding(.top, 38)
                line("$840.00 to go, out of $2,400.00.", .body).padding(.top, 16).padding(.bottom, 14)
            }
            .frame(maxWidth: .infinity)
        case .plan:
            line("For each day", .label).padding(.top, 6)
            figure(180).padding(.top, 12)
            line("To spend, once bills are covered.", .body).padding(.top, 14)
            VStack(spacing: 0) {
                sum("Comes in, after tax", "$2,860")
                sum("Kept for savings", "$300")
                sum("Bills", "$1,335.58")
            }
            .padding(.top, 16)
            choices(["USD", "EUR", "GBP", "PHP"]).padding(.top, 4)
        }
    }

    // MARK: Parts

    private var pad: some View {
        VStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { _ in
                        SkeletonBlock(width: 18, height: 22, radius: 6).frame(maxWidth: .infinity).frame(height: isShort ? 46 : 56)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    private var icons: some View {
        HStack(spacing: 22) {
            ForEach(0..<7, id: \.self) { _ in Circle().fill(Palette.skeleton).frame(width: 24, height: 24) }
        }
        .frame(minHeight: Space.target)
    }

    private func figure(_ width: CGFloat) -> some View { SkeletonBlock(width: width, height: 54, radius: 14) }

    private func line(_ sample: String, _ style: TypeStyle) -> some View {
        Text(verbatim: sample).typeStyle(style).skeletonText()
    }

    private func choices(_ samples: [String]) -> some View {
        HStack(spacing: 24) {
            ForEach(samples, id: \.self) { line($0, .label).lineLimit(1).frame(minHeight: Space.target) }
        }
    }

    private func field(_ sample: String, hasIcon: Bool = true) -> some View {
        HStack(spacing: 12) {
            if hasIcon { Circle().fill(Palette.skeleton).frame(width: 20, height: 20) }
            line(sample, .label).lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.hairline).frame(height: 1) }
    }

    private func sum(_ title: String, _ sample: String) -> some View {
        HStack {
            line(title, .label)
            Spacer()
            line(sample, .amount)
        }
        .lineLimit(1)
        .frame(minHeight: 50)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.hairline).frame(height: 1) }
    }
}

#Preview("Forms loading") {
    ScrollView {
        VStack(spacing: 40) {
            ForEach(FormKind.allCases, id: \.self) { form in
                FormSkeleton(form: form, isNew: true)
                FormSkeleton(form: form)
            }
        }
    }
    .background(Palette.sheet)
}
