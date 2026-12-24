import SwiftUI

/// Live Start Page Wallpaper Preview Sheet before committing a background photo.
/// Lets the user inspect readability and adjust the dim overlay slider (0% – 75%).
struct WallpaperPreviewSheet: View {
    let image: UIImage
    @State var dimAmount: Double
    let lang: AppLanguage
    let onApply: (Double) -> Void
    let onCancel: () -> Void

    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // Phone Frame Preview
                ZStack {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 240, height: 470)
                        .clipped()

                    Color.black.opacity(dimAmount)

                    // Mini Start Page Mockup
                    VStack(spacing: 14) {
                        HStack {
                            Circle().fill(Color.white.opacity(0.28)).frame(width: 22, height: 22)
                            Spacer()
                            Circle().fill(Color.white.opacity(0.28)).frame(width: 22, height: 22)
                        }
                        .padding(.top, 16)

                        Spacer().frame(height: 18)

                        Text("Nvism")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)

                        Capsule()
                            .fill(Color.white.opacity(0.88))
                            .frame(height: 34)
                            .overlay(alignment: .leading) {
                                Text(tr("search_or_url"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.black.opacity(0.5))
                                    .padding(.leading, 12)
                            }

                        HStack(spacing: 8) {
                            Capsule().fill(Color.white.opacity(0.82)).frame(height: 26)
                            Capsule().fill(Color.white.opacity(0.82)).frame(height: 26)
                        }

                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.white.opacity(0.90))
                            .frame(height: 62)

                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.white.opacity(0.90))
                            .frame(height: 76)

                        Spacer()
                    }
                    .padding(.horizontal, 14)
                }
                .frame(width: 240, height: 470)
                .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1.5)
                )

                // Dim Slider
                VStack(spacing: 8) {
                    HStack {
                        Text(tr("wallpaper_dim"))
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(Int((dimAmount * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $dimAmount, in: 0.0...0.75, step: 0.05)
                }
                .padding(.horizontal, 24)

                Spacer(minLength: 0)
            }
            .padding(.top, 16)
            .background(NVColor.canvas.ignoresSafeArea())
            .navigationTitle(tr("wallpaper_preview_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(tr("cancel")) { onCancel() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("apply")) { onApply(dimAmount) }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
