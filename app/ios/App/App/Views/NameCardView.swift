import SwiftUI

/// Shown once per phone, after the first Game Center sign-in, in any Game Shelf app: the name other players will see,
/// which Apple may have made up. "Change name" opens Apple's own profile screen.
struct NameCardView: View {
    let name: String
    let keep: () -> Void
    let change: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "person.crop.circle.badge.checkmark").font(.system(size: 48)).foregroundStyle(Theme.lavender)
                .padding(.top, 28)
            Text("Your leaderboard name").font(.title2.bold())
            (Text("On leaderboards you'll appear as ") + Text(name).bold().foregroundColor(.white) + Text("."))
                .font(.body).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).padding(.horizontal, 28)
                .accessibilityIdentifier("name-card-text")
            Spacer(minLength: 0)
            Button(action: change) {
                Text("Change name").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(.white)
                    .background(Theme.violet, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityIdentifier("name-change")
            Button("Keep it", action: keep).keyboardShortcut(.cancelAction).foregroundStyle(Theme.muted).accessibilityIdentifier("name-keep")
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.ink)
    }
}
