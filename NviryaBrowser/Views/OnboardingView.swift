import SwiftUI

// MARK: - First-Launch ChatGPT-Style Privacy & Terms Onboarding

struct OnboardingView: View {
    @EnvironmentObject var appState: AppState
    @State private var showPrivacyDoc: Bool = false
    @State private var showTermsDoc: Bool = false
    @State private var appear: Bool = false

    private var lang: AppLanguage { appState.settings.language }
    private func tr(_ key: String) -> String { L10n.t(key, lang: lang) }

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 26) {
                        // Top Brand & Shield Emblem
                        HStack(spacing: 14) {
                            Image("LaunchLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 52, height: 52)
                                .padding(6)
                                .background(
                                    Color(uiColor: .secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                                )
                                .shadow(color: Color.black.opacity(0.08), radius: 8, y: 3)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Nvirya Browser")
                                    .font(.headline)
                                Text("Local-first · iOS Native")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.top, 28)

                        // Headline
                        VStack(alignment: .leading, spacing: 10) {
                            Text(tr("onboarding_title"))
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .fixedSize(horizontal: false, vertical: true)

                            Text(tr("onboarding_subtitle"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        // 3 Structured Transparency Rows (ChatGPT-style clarity)
                        VStack(spacing: 18) {
                            onboardingRow(
                                icon: "iphone.gen3",
                                color: .blue,
                                title: tr("onboarding_item1_title"),
                                desc: tr("onboarding_item1_desc")
                            )
                            onboardingRow(
                                icon: "globe.badge.chevron.backward",
                                color: .orange,
                                title: tr("onboarding_item2_title"),
                                desc: tr("onboarding_item2_desc")
                            )
                            onboardingRow(
                                icon: "shield.checkered",
                                color: .green,
                                title: tr("onboarding_item3_title"),
                                desc: tr("onboarding_item3_desc")
                            )
                        }
                        .padding(18)
                        .background(
                            Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                        )

                        // Direct Document Cards
                        HStack(spacing: 10) {
                            Button {
                                showPrivacyDoc = true
                                HapticsManager.shared.tap()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "hand.raised.fill")
                                        .font(.caption.weight(.semibold))
                                    Text(tr("privacy_notice"))
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.primary)
                            }
                            .buttonStyle(NVSpringButtonStyle())

                            Button {
                                showTermsDoc = true
                                HapticsManager.shared.tap()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.text.fill")
                                        .font(.caption.weight(.semibold))
                                    Text(tr("terms_of_use"))
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.primary)
                            }
                            .buttonStyle(NVSpringButtonStyle())
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                    .opacity(appear ? 1 : 0)
                    .offset(y: appear ? 0 : 14)
                }

                // Bottom Sticky CTA
                VStack(spacing: 12) {
                    Text("\(tr("onboarding_legal_prefix")) \(tr("privacy_notice")) & \(tr("terms_of_use")).")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)

                    Button {
                        withAnimation(NVSpring.bouncy) {
                            appState.settings.hasAcceptedOnboarding = true
                            appState.saveState()
                        }
                        HapticsManager.shared.success()
                    } label: {
                        Text(tr("onboarding_accept"))
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(appState.settings.accent.color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(NVSpringButtonStyle(scale: 0.96))
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 20)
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
                .font(.system(size: 16, weight: .semibold))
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
        }
    }
}

// MARK: - Full Privacy Notice Reader Sheet (v1.0)

struct PrivacyNoticeDocumentView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nvirya Browser — Privacy Notice")
                            .font(.title2.bold())
                        Text("Phiên bản: 1.0 · Ngày có hiệu lực: 12/12/2026")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    legalSection("1. Giới thiệu", """
Nvirya Browser được xây dựng với định hướng bảo vệ quyền riêng tư và hạn chế tối đa việc thu thập dữ liệu người dùng.

Ứng dụng được thiết kế theo mô hình local-first: dữ liệu duyệt web được xử lý và lưu trữ trên thiết bị của người dùng. Nvirya Browser không yêu cầu tài khoản, không triển khai telemetry và không gửi dữ liệu sử dụng về máy chủ của Nvirya.

Thông báo này giải thích cách ứng dụng xử lý dữ liệu và những giới hạn liên quan đến quyền riêng tư khi sử dụng trình duyệt.
""")

                    legalSection("2. Dữ liệu Nvirya Browser xử lý", """
Để cung cấp các chức năng duyệt web, ứng dụng có thể xử lý và lưu trữ cục bộ trên thiết bị:
• Lịch sử duyệt web (không lưu đối với thẻ riêng tư).
• Bookmark, danh sách đọc và các trang đã lưu.
• Tab đang mở, nhóm tab và thông tin điều hướng.
• Cookie và dữ liệu website do trình duyệt quản lý.
• Tệp được tải xuống trong thư mục ứng dụng.
• Cài đặt, tùy chọn giao diện, tỉ lệ phóng trang và hồ sơ website.

Những dữ liệu này chỉ phục vụ chức năng trên thiết bị và không được Nvirya Browser chủ động gửi về máy chủ của Nvirya.
""")

                    legalSection("3. Telemetry và phân tích sử dụng", """
Nvirya Browser không triển khai telemetry. Ứng dụng không chủ động gửi về Nvirya:
• Lịch sử duyệt web hoặc URL người dùng truy cập.
• Từ khóa tìm kiếm.
• Thống kê sử dụng ứng dụng.
• Báo cáo crash hoặc dữ liệu chẩn đoán tự động.

Nvirya Browser không sử dụng dữ liệu duyệt web để xây dựng hồ sơ người dùng hoặc phục vụ quảng cáo.
""")

                    legalSection("4. Bộ lọc quảng cáo và bảo vệ quyền riêng tư", """
Nvirya Browser sử dụng bộ lọc đóng gói sẵn trong ứng dụng kết hợp quy tắc người dùng tự cấu hình:
• Các quy tắc lọc được xử lý trực tiếp trên thiết bị theo khả năng của WebKit.
• Người dùng có thể chủ động bật/tắt Lá chắn Nvirya theo từng website hoặc cập nhật bộ lọc tùy chọn.
• Hiệu quả lọc có thể khác nhau tùy website, nội dung và kỹ thuật quảng cáo được sử dụng.
""")

                    legalSection("5. Website và dịch vụ bên thứ ba", """
Nvirya Browser là công cụ truy cập Internet, không thể kiểm soát toàn bộ hoạt động của các website bên thứ ba. Khi bạn truy cập website, website đó và dịch vụ tích hợp (như công cụ tìm kiếm, máy chủ DoH bạn chọn, hoặc biểu tượng favicon) có thể nhận địa chỉ IP công khai, thông tin trình duyệt và yêu cầu mạng thông thường theo chính sách riêng của họ.
""")

                    legalSection("6. Lưu trữ và quyền kiểm soát của người dùng", """
Bạn có thể xóa lịch sử, cookie, dữ liệu website hoặc toàn bộ dữ liệu duyệt web trực tiếp trong Cài đặt > Quyền riêng tư & Bảo mật bất kỳ lúc nào. Khi bật chế độ Riêng tư (Private), trình duyệt sử dụng kho dữ liệu không bền vững (non-persistent) và không ghi vào lịch sử hoặc Truy cập gần đây.
""")

                    legalSection("7. Liên hệ", """
Mọi câu hỏi liên quan đến quyền riêng tư vui lòng liên hệ:
• Nhà phát triển: Saiky988 (Tuấn Khang)
• Email hỗ trợ: support@nvirya.com
• Website: https://nvirya.com
""")
                }
                .padding(20)
            }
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

// MARK: - Full Terms of Use Reader Sheet (v1.0)

struct TermsOfUseDocumentView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nvirya Browser — Terms of Use")
                            .font(.title2.bold())
                        Text("Phiên bản: 1.0 · Ngày có hiệu lực: 12/12/2026")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    legalSection("1. Chấp nhận điều khoản", """
Bằng việc cài đặt và sử dụng Nvirya Browser, bạn đồng ý với các Điều khoản sử dụng này. Nếu bạn không đồng ý, vui lòng ngừng sử dụng và gỡ cài đặt ứng dụng khỏi thiết bị.
""")

                    legalSection("2. Phạm vi phần mềm", """
Nvirya Browser là trình duyệt web chạy cục bộ trên iOS sử dụng nền tảng WebKit của Apple, cung cấp các tính năng duyệt web đa thẻ, chia đôi màn hình, chế độ PC, bong bóng nổi, chặn quảng cáo và công cụ dành cho nhà phát triển (DevTools).
""")

                    legalSection("3. Trách nhiệm người dùng", """
Bạn hoàn toàn chịu trách nhiệm về nội dung bạn truy cập, tệp bạn tải xuống, userscript hoặc quy tắc chặn tùy chỉnh bạn thêm vào ứng dụng, cũng như việc tuân thủ pháp luật hiện hành và điều khoản của các website bên thứ ba.
""")

                    legalSection("4. Tính năng chặn quảng cáo & Bảo mật", """
Lá chắn Nvirya, cảnh báo chuyển hướng/popup, DoH DNS và các biện pháp giảm nhận diện trình duyệt được cung cấp nhằm nâng cao trải nghiệm duyệt web nhưng không đảm bảo chặn 100% quảng cáo, mã độc hay mang lại ẩn danh tuyệt đối trên Internet.
""")

                    legalSection("5. Tuyên bố miễn trừ trách nhiệm", """
Ứng dụng được cung cấp theo nguyên trạng ("AS IS") không kèm bảo đảm tuyệt đối về tính liên tục hoặc tương thích với mọi website bên thứ ba. Nhà phát triển không chịu trách nhiệm đối với nội dung, tổn thất dữ liệu hoặc sự cố phát sinh từ website bên thứ ba.
""")

                    legalSection("6. Cập nhật & Liên hệ", """
Điều khoản có thể được cập nhật theo các phiên bản mới của Nvirya Browser.
• Nhà phát triển: Saiky988 (Tuấn Khang)
• Email hỗ trợ: support@nvirya.com
""")
                }
                .padding(20)
            }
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
