import SwiftUI

/// The one-time card after the first Game Center sign-in: the name Apple gave the player, and a way to change it.
/// Shared with Slate's (slate/ios), in Rungs' night-wood look.
struct NameCardView: View {
    let name: String
    let keep: () -> Void
    let change: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "person.crop.circle.badge.checkmark").font(.system(size: 48)).foregroundStyle(Theme.gold)
                .padding(.top, 28)
            Text("Your leaderboard name").font(Theme.title(24)).foregroundStyle(Theme.cream)
            (Text("On leaderboards you'll appear as ") + Text(name).bold().foregroundColor(Theme.cream) + Text("."))
                .font(.system(size: 17)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).padding(.horizontal, 28)
                .accessibilityIdentifier("name-card-text")
            Spacer(minLength: 0)
            GoldButton(title: "Change name", action: change).accessibilityIdentifier("name-change")
            Button("Keep it", action: keep).foregroundStyle(Theme.muted).accessibilityIdentifier("name-keep")
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NightBackground())
    }
}
