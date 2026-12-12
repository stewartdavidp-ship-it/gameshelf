import SwiftUI

/// The one-time card after the first Game Center sign-in: the name Apple gave the player, and a way to change it.
/// Same words and buttons as Slate's, in Parity's colors.
struct NameCardView: View {
    let name: String
    let keep: () -> Void
    let change: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "person.crop.circle.badge.checkmark").font(.system(size: 48)).foregroundStyle(Theme.ok)
                .padding(.top, 28)
            Text("Your leaderboard name").font(.system(size: 22, weight: .bold, design: .serif)).foregroundStyle(Theme.ink)
            (Text("On leaderboards you'll appear as ") + Text(name).bold().foregroundColor(Theme.ink) + Text("."))
                .font(Theme.text(17)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).padding(.horizontal, 28)
                .accessibilityIdentifier("name-card-text")
            Spacer(minLength: 0)
            Button(action: change) {
                Text("Change name").font(Theme.text(18, .bold))
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Theme.bgDeep)
                    .background(Theme.ok, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .accessibilityIdentifier("name-change")
            Button("Keep it", action: keep).foregroundStyle(Theme.muted).accessibilityIdentifier("name-keep")
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ParityBackground())
    }
}
