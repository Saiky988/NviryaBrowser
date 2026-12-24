import SwiftUI

// MARK: - Flagship Apple-Native Privacy & Terms Onboarding (Smooth Animated Exit)

struct OnboardingView: View {
    @EnvironmentObject var appState: AppState
    var onComplete: () -> Void = {}

    @State private var showPrivacyDoc: Bool = false
    @State private var showTermsDoc: Bool = false
    @State private var appear: Bool = false
    @State private var acceptedTransition: Bool = false

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    var body: some View {
        ZStack {
            // Subtle Apple-native grouped canvas with soft top accent aura
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()

            VStack {
                RadialGradient(
                    colors: [appState.settings.accent.color.opacity(0.16), .clear],
                    center: .top,
                    startRadius: 10,
                    endRadius: 340
                )
                .frame(height: 320)
                Spacer()
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        // Centered Flagship Emblem
                        VStack(spacing: 12) {
                            Image("LaunchLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 68, height: 68)
                                .padding(10)
                                .background(
                                    Color(uiColor: .secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                                )
                                .shadow(color: Color.black.opacity(0.08), radius: 12, y: 5)

                            Text(tr("onboarding_title"))
                                .font(.system(size: 27, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(tr("onboarding_subtitle"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 6)
                        }
                        .padding(.top, 26)

                        // Crisp Elevated Feature Card (Pops cleanly on both Light & Dark mode)
                        VStack(spacing: 0) {
                            onboardingRow(
                                icon: "iphone.gen3",
                                color: .blue,
                                title: tr("onboarding_item1_title"),
                                desc: tr("onboarding_item1_desc")
                            )
                            NVDivider().padding(.leading, 62)
                            onboardingRow(
                                icon: "globe.badge.chevron.backward",
                                color: .orange,
                                title: tr("onboarding_item2_title"),
                                desc: tr("onboarding_item2_desc")
                            )
                            NVDivider().padding(.leading, 62)
                            onboardingRow(
                                icon: "shield.checkered",
                                color: .green,
                                title: tr("onboarding_item3_title"),
                                desc: tr("onboarding_item3_desc")
                            )
                        }
                        .background(
                            Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.6)
                        )

                        // Clean Untruncated Legal Pill Links
                        HStack(spacing: 10) {
                            Button {
                                showPrivacyDoc = true
                                HapticsManager.shared.tap()
                            } label: {
                                Label(tr("privacy_short"), systemImage: "hand.raised.fill")
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                                    .foregroundStyle(.primary)
                            }
                            .buttonStyle(NVSpringButtonStyle())

                            Button {
                                showTermsDoc = true
                                HapticsManager.shared.tap()
                            } label: {
                                Label(tr("terms_short"), systemImage: "doc.text.fill")
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                                    .foregroundStyle(.primary)
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 22)
                    .opacity(appear ? (acceptedTransition ? 0.35 : 1) : 0)
                    .scaleEffect(appear ? (acceptedTransition ? 0.96 : 1) : 0.95)
                    .offset(y: appear ? 0 : 16)
                }

                // Bottom Sticky CTA with Checkmark Morph Animation
                VStack(spacing: 10) {
                    Text("\(tr("onboarding_legal_prefix")) \(tr("privacy_short")) & \(tr("terms_short")).")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Button {
                        guard !acceptedTransition else { return }
                        HapticsManager.shared.success()
                        withAnimation(NVSpring.bouncy) {
                            acceptedTransition = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
                            appState.settings.hasAcceptedOnboarding = true
                            appState.saveState()
                            onComplete()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if acceptedTransition {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.headline)
                                    .transition(.scale.combined(with: .opacity))
                            }
                            Text(acceptedTransition ? tr("welcome_ready") : tr("onboarding_accept"))
                                .font(.headline)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            acceptedTransition ? Color.green : appState.settings.accent.color,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.96))
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 18)
                .background(.ultraThinMaterial)
            }
        }
        .onAppear {
            withAnimation(NVSpring.smooth) {
                appear = true
            }
        }
        .sheet(isPresented: $showPrivacyDoc) {
            PrivacyNoticeDocumentView()
        }
        .sheet(isPresented: $showTermsDoc) {
            TermsOfUseDocumentView()
        }
    }

    private func onboardingRow(icon: String, color: Color, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

// MARK: - Privacy Notice Reader Sheet (v2.0)

struct PrivacyNoticeDocumentView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nvism — Privacy Notice")
                            .font(.title2.bold())
                        Text("Phiên bản: 2.0 · Ngày có hiệu lực: 24/12/2026")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    legalSection("1. Giới thiệu", """
Nvism (com.nvirya.browser) được xây dựng theo định hướng bảo vệ quyền riêng tư và mô hình local-first: toàn bộ dữ liệu duyệt web được xử lý và lưu trữ ngay trên thiết bị của bạn.

Ứng dụng không yêu cầu tạo tài khoản Nvism, không triển khai telemetry hay analytics, và không gửi lịch sử duyệt web về máy chủ của Nvirya.
""")

                    legalSection("2. Dữ liệu lưu cục bộ trên thiết bị", """
• Lịch sử duyệt web (không lưu đối với thẻ Ẩn danh).
• Dấu trang, danh sách đọc, ghi chú và các trang đã lưu offline (PDF/WebArchive).
• Thẻ đang mở, nhóm thẻ, ảnh thu nhỏ (được nén JPEG và giới hạn tự động).
• Cookie, cache web và dữ liệu website do WebKit quản lý (hỗ trợ giới hạn & tự động dọn).
• Tệp đã tải về trong thư mục ứng dụng.
• Cài đặt giao diện, ảnh nền trang chủ, hồ sơ website và userscripts do bạn cài.
""")

                    legalSection("3. Cập nhật AdGuard Lite OTA", """
Để cập nhật bộ lọc quảng cáo nhanh chóng không cần cài lại ứng dụng, Nvism định kỳ kiểm tra manifest công khai tại https://adblock.nvirya.com (không gửi lịch sử, URL hay mã định danh người dùng).

Mọi bản script tải về đều được xác thực toàn vẹn bằng SHA-256 và chữ ký số Ed25519 (CryptoKit) trước khi áp dụng, và luôn có bản dự phòng tích hợp sẵn.
""")

                    legalSection("4. Tài khoản Google & Hồ sơ tuỳ chỉnh", """
Nvism không tích hợp SDK theo dõi của Google và không thu thập mật khẩu hay mã OAuth. Khi bạn chọn đăng nhập Google, trình duyệt mở trực tiếp trang chính thức của Google và dùng kho cookie cục bộ chuẩn của WKWebView. Tên, email và ảnh đại diện hiển thị ở góc trên Start Page chỉ được lưu cục bộ trong thiết bị để tiện nhận diện và chuyển đổi nhanh.
""")

                    legalSection("5. Dịch vụ bên thứ ba", """
Khi bạn truy cập website hoặc bật tính năng tuỳ chọn (công cụ tìm kiếm, DNS over HTTPS bạn chọn, tải favicon từ dịch vụ chuẩn), các máy chủ đó chỉ nhận yêu cầu mạng thông thường theo chính sách riêng của họ.
""")

                    legalSection("6. Quyền kiểm soát dữ liệu", """
Bạn có thể giới hạn dung lượng cache (50 / 100 / 200 / 500 MB), bật tự dọn cache khi vượt mức, hoặc xoá lịch sử, cookie và dữ liệu từng trang bất kỳ lúc nào trong Cài đặt > Bộ nhớ & Cache. Chế độ Ẩn danh dùng kho dữ liệu tạm thời (non-persistent) và hỗ trợ khoá bằng Face ID.
""")

                    legalSection("7. Liên hệ", """
• Nhà phát triển: Saiky988 (Tuấn Khang)
• Email hỗ trợ: support@nvirya.com
• Website: https://nvirya.com
""")
                }
                .padding(20)
            }
            .background(NVColor.canvas.ignoresSafeArea())
            .navigationTitle("Privacy Notice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func legalSection(_ heading: String, _ content: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(heading)
                .font(.headline)
            Text(content)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Terms of Use Reader Sheet (v2.0)

struct TermsOfUseDocumentView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nvism — Terms of Use")
                            .font(.title2.bold())
                        Text("Phiên bản: 2.0 · Ngày có hiệu lực: 24/12/2026")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    legalSection("1. Chấp nhận điều khoản", """
Bằng việc cài đặt và sử dụng Nvism, bạn đồng ý với các Điều khoản sử dụng này. Nếu không đồng ý, vui lòng ngừng sử dụng và gỡ cài đặt ứng dụng khỏi thiết bị.
""")

                    legalSection("2. Phạm vi phần mềm", """
Nvism là trình duyệt web chạy cục bộ trên iOS dựa trên WebKit của Apple, cung cấp duyệt web đa thẻ, nhóm thẻ, chia đôi màn hình, chế độ máy tính, bóng nổi, chặn quảng cáo (WKContentRuleList + AdGuard Lite OTA), lưu trang offline và công cụ dành cho nhà phát triển (DevTools).
""")

                    legalSection("3. Trách nhiệm người dùng", """
Bạn tự chịu trách nhiệm về nội dung truy cập, tệp tải xuống, userscript, danh sách lọc hoặc quy tắc tuỳ chỉnh bạn thêm vào ứng dụng, cũng như việc tuân thủ pháp luật hiện hành và điều khoản của các website bên thứ ba.
""")

                    legalSection("4. Chặn quảng cáo & Bảo mật", """
Lá chắn Nvism, cảnh báo chuyển hướng/popup, DoH DNS, giới hạn cache tự động và biện pháp giảm nhận diện trình duyệt nhằm nâng cao trải nghiệm và an toàn, nhưng không đảm bảo chặn 100% quảng cáo, mã độc hoặc ẩn danh tuyệt đối.
""")

                    legalSection("5. Miễn trừ trách nhiệm", """
Ứng dụng được cung cấp theo nguyên trạng ("AS IS") không kèm bảo đảm tuyệt đối về tính liên tục hoặc tương thích với mọi website bên thứ ba. Nhà phát triển không chịu trách nhiệm đối với nội dung, gián đoạn hay tổn thất phát sinh từ website/dịch vụ bên thứ ba.
""")

                    legalSection("6. Cập nhật & Liên hệ", """
Điều khoản có thể được cập nhật theo các phiên bản mới của Nvism.
• Nhà phát triển: Saiky988 (Tuấn Khang)
• Email hỗ trợ: support@nvirya.com
• Website: https://nvirya.com
""")
                }
                .padding(20)
            }
            .background(NVColor.canvas.ignoresSafeArea())
            .navigationTitle("Terms of Use")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func legalSection(_ heading: String, _ content: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(heading)
                .font(.headline)
            Text(content)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
