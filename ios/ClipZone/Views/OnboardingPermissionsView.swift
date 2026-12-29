import SwiftUI

private let permPurple = Color(red: 0.66, green: 0.33, blue: 0.97)
private let permBg = Color(red: 0.02, green: 0.01, blue: 0.04)
private let permCard = Color(red: 0.08, green: 0.06, blue: 0.12)

struct OnboardingPermissionsView: View {
    @ObservedObject var permissions: PermissionManager

    var body: some View {
        VStack(spacing: 18) {
            Spacer()

            Image("CoverBanner")
                .resizable()
                .scaledToFill()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .overlay(RoundedRectangle(cornerRadius: 28).stroke(permPurple, lineWidth: 2))
                .shadow(color: permPurple.opacity(0.45), radius: 18)

            VStack(spacing: 6) {
                Text("Bem-vindo ao iOS Clipper")
                    .font(.title2.bold())
                    .foregroundColor(.white)
                Text("Libere as permissões abaixo para salvar replays na Galeria, gravar sua voz e avisar quando o clipe for salvo.")
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }

            VStack(spacing: 10) {
                permRow(
                    icon: "photo.on.rectangle.angled",
                    title: "Galeria (Fotos)",
                    subtitle: "Obrigatório para salvar os últimos 30s/60s",
                    granted: permissions.photosGranted
                )
                permRow(
                    icon: "mic.fill",
                    title: "Microfone",
                    subtitle: "Opcional para gravar sua voz junto no clipe",
                    granted: permissions.micGranted
                )
                permRow(
                    icon: "bell.badge.fill",
                    title: "Notificações",
                    subtitle: "Confirma quando o clipe for salvo jogando",
                    granted: permissions.notificationsGranted
                )
            }
            .padding(.horizontal, 16)

            Spacer()

            VStack(spacing: 10) {
                Button {
                    permissions.requestAll {
                        withAnimation(.easeInOut) {
                            permissions.hasCompletedOnboarding = true
                        }
                    }
                } label: {
                    Text("Permitir Tudo e Continuar")
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(LinearGradient(colors: [permPurple, Color.purple], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 16))
                        .shadow(color: permPurple.opacity(0.4), radius: 12)
                }

                Button("Agora não") {
                    withAnimation(.easeInOut) {
                        permissions.hasCompletedOnboarding = true
                    }
                }
                .font(.footnote)
                .foregroundColor(.gray)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .background(permBg.ignoresSafeArea())
        .onAppear { permissions.refreshStatus() }
    }

    private func permRow(icon: String, title: String, subtitle: String, granted: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(permPurple)
                .frame(width: 38, height: 38)
                .background(permPurple.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold()).foregroundColor(.white)
                Text(subtitle).font(.caption2).foregroundColor(.gray)
            }
            Spacer()
            Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                .foregroundColor(granted ? .green : .gray.opacity(0.5))
        }
        .padding(12)
        .background(permCard, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}
