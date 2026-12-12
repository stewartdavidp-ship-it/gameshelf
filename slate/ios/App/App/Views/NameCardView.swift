import SwiftUI

/// The one-time card after the first Game Center sign-in: the name Apple gave the player, and a way to change it.
struct NameCardView: View {
    let name: String
    let keep: () -> Void
    let change: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "person.crop.circle.badge.checkmark").font(.system(size: 48)).foregroundStyle(Theme.gold)
                .padding(.top, 28)
            Text("Your leaderboard name").font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(Theme.chalk)
            (Text("On leaderboards you'll appear as ") + Text(name).bold().foregroundColor(Theme.chalk) + Text("."))
                .font(.system(size: 17, design: .rounded)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).padding(.horizontal, 28)
                .accessibilityIdentifier("name-card-text")
            Spacer(minLength: 0)
            Button(action: change) {
                Text("Change name").font(.system(size: 18, weight: .heavy, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color(red: 0.14, green: 0.11, blue: 0.04))
                    .background(Theme.gold, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityIdentifier("name-change")
            Button("Keep it", action: keep).foregroundStyle(Theme.muted).accessibilityIdentifier("name-keep")
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SlateBackground())
    }
}
