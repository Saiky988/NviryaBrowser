import Foundation
import SwiftUI

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system = "System"
    case vietnamese = "vi"
    case english = "en"
    case chinese = "zh"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System / Hệ thống"
        case .vietnamese: return "Tiếng Việt"
        case .english: return "English"
        case .chinese: return "简体中文"
        }
    }

    var resolvedCode: String {
        switch self {
        case .vietnamese: return "vi"
        case .english: return "en"
        case .chinese: return "zh"
        case .system:
            let pref = Locale.preferredLanguages.first?.lowercased() ?? "en"
            if pref.hasPrefix("vi") { return "vi" }
            if pref.hasPrefix("zh") { return "zh" }
            return "en"
        }
    }
}

enum L10n {
    static func t(_ key: String, lang: AppLanguage) -> String {
        let code = lang.resolvedCode
        if let table = tables[code], let val = table[key] {
            return val
        }
        return tables["en"]?[key] ?? key
    }

    private static let tables: [String: [String: String]] = [
        "en": [
            "search_placeholder": "Search or enter website",
            "private_search": "Private Search",
            "private_session": "Non-persistent session",
            "native_browser": "Native iOS Browser",
            "shield_title": "Nvirya Shield",
            "blocked": "blocked",
            "cleaned": "links cleaned",
            "favorites": "Favorites",
            "quick_access": "Quick Access",
            "recently_visited": "Recently Visited",
            "bookmarks": "Bookmarks",
            "reading_list": "Reading List",
            "downloads": "Downloads",
            "commands": "Commands",
            "split_view": "Split View",
            "tabs": "Tabs",
            "private": "Private",
            "done": "Done",
            "cancel": "Cancel",
            "settings": "Settings",
            "language": "Language",
            "general": "General",
            "appearance": "Appearance",
            "theme": "Theme",
            "accent_color": "Accent Color",
            "layout_feel": "Desktop Mode & Layout",
            "desktop_mode": "Browser Desktop Mode (PC)",
            "desktop_scale": "Desktop Viewport Scale",
            "address_bar_pos": "Address Bar Position",
            "auto_hide_bar": "Auto-hide Bar on Scroll",
            "fab_toggle": "Floating Action Button",
            "devtools_fab": "DevTools Floating Button",
            "devtools_autohide": "Auto-hide DevTools",
            "haptics": "Haptic Feedback",
            "customize_toolbar": "Customize Toolbar",
            "start_page": "Start Page",
            "choose_bg": "Choose Custom Background",
            "remove_bg": "Remove Custom Background",
            "search_section": "Search",
            "search_engine": "Search Engine",
            "search_suggestions": "Search Suggestions",
            "privacy_security": "Privacy & Security",
            "faceid_private": "Lock Private Tabs (Face ID)",
            "autoclear_exit": "Auto-Clear on Exit",
            "doh_label": "DNS over HTTPS (DoH)",
            "test_doh": "Test DoH Resolver",
            "clear_all_data": "Clear All Browsing Data",
            "backup_section": "Backup & Portable Config",
            "export_config": "Export Portable Config (JSON)",
            "restore_config": "Restore Config from JSON",
            "about": "About",
            "developer": "Developer",
            "support": "Support",
            "bundle_id": "Bundle ID",
            "version": "Version",
            "scan_qr": "Scan QR",
            "paste_go": "Paste & Go",
            "copy_url": "Copy URL",
            "qr_code": "QR Code",
            "search_open_tabs": "Search open tabs",
            "exit_split": "Exit Split",
            "swap": "Swap",
            "pc_mode_on": "PC Mode On",
            "pc_mode": "PC Mode",
            "add_favorite": "Add"
        ],
        "vi": [
            "search_placeholder": "Tìm kiếm hoặc nhập địa chỉ web",
            "private_search": "Tìm kiếm riêng tư",
            "private_session": "Phiên duyệt không lưu lịch sử",
            "native_browser": "Trình duyệt iOS Native",
            "shield_title": "Lá chắn Nvirya",
            "blocked": "đã chặn",
            "cleaned": "link đã lọc",
            "favorites": "Yêu thích",
            "quick_access": "Truy cập nhanh",
            "recently_visited": "Truy cập gần đây",
            "bookmarks": "Dấu trang",
            "reading_list": "Danh sách đọc",
            "downloads": "Tải xuống",
            "commands": "Bảng lệnh",
            "split_view": "Chia đôi màn",
            "tabs": "Thẻ",
            "private": "Riêng tư",
            "done": "Xong",
            "cancel": "Hủy",
            "settings": "Cài đặt",
            "language": "Ngôn ngữ",
            "general": "Chung",
            "appearance": "Giao diện",
            "theme": "Chủ đề",
            "accent_color": "Màu nhấn",
            "layout_feel": "Chế độ PC & Bố cục",
            "desktop_mode": "Chế độ Trình duyệt PC",
            "desktop_scale": "Tỉ lệ khung hình PC",
            "address_bar_pos": "Vị trí thanh địa chỉ",
            "auto_hide_bar": "Tự ẩn thanh khi cuộn",
            "fab_toggle": "Nút nổi thao tác nhanh",
            "devtools_fab": "Nút nổi DevTools",
            "devtools_autohide": "Tự ẩn DevTools khi đổi trang",
            "haptics": "Phản hồi rung",
            "customize_toolbar": "Tùy chỉnh thanh công cụ",
            "start_page": "Trang chủ",
            "choose_bg": "Chọn ảnh nền trang chủ",
            "remove_bg": "Xóa ảnh nền tùy chỉnh",
            "search_section": "Tìm kiếm",
            "search_engine": "Công cụ tìm kiếm",
            "search_suggestions": "Gợi ý tìm kiếm",
            "privacy_security": "Quyền riêng tư & Bảo mật",
            "faceid_private": "Khóa thẻ riêng tư (Face ID)",
            "autoclear_exit": "Tự xóa dữ liệu khi thoát",
            "doh_label": "DNS qua HTTPS (DoH)",
            "test_doh": "Kiểm tra máy chủ DoH",
            "clear_all_data": "Xóa toàn bộ dữ liệu duyệt web",
            "backup_section": "Sao lưu & Khôi phục",
            "export_config": "Xuất cấu hình di động (JSON)",
            "restore_config": "Khôi phục từ JSON",
            "about": "Thông tin ứng dụng",
            "developer": "Nhà phát triển",
            "support": "Hỗ trợ",
            "bundle_id": "Mã gói (Bundle ID)",
            "version": "Phiên bản",
            "scan_qr": "Quét QR",
            "paste_go": "Dán & Mở",
            "copy_url": "Sao chép URL",
            "qr_code": "Mã QR",
            "search_open_tabs": "Tìm kiếm thẻ đang mở",
            "exit_split": "Thoát chia đôi",
            "swap": "Đổi bên",
            "pc_mode_on": "Chế độ PC: Bật",
            "pc_mode": "Chế độ PC",
            "add_favorite": "Thêm"
        ],
        "zh": [
            "search_placeholder": "搜索或输入网址",
            "private_search": "无痕搜索",
            "private_session": "无痕浏览会话",
            "native_browser": "原生 iOS 浏览器",
            "shield_title": "Nvirya 防护盾",
            "blocked": "已拦截",
            "cleaned": "已净化链接",
            "favorites": "收藏网站",
            "quick_access": "快捷入口",
            "recently_visited": "最近访问",
            "bookmarks": "书签",
            "reading_list": "阅读列表",
            "downloads": "下载管理",
            "commands": "命令面板",
            "split_view": "分屏浏览",
            "tabs": "标签页",
            "private": "无痕",
            "done": "完成",
            "cancel": "取消",
            "settings": "设置",
            "language": "语言",
            "general": "通用",
            "appearance": "外观",
            "theme": "主题",
            "accent_color": "强调色",
            "layout_feel": "桌面模式与布局",
            "desktop_mode": "PC 桌面浏览器模式",
            "desktop_scale": "桌面视口缩放",
            "address_bar_pos": "地址栏位置",
            "auto_hide_bar": "滚动时自动隐藏",
            "fab_toggle": "悬浮快捷按钮",
            "devtools_fab": "开发者工具悬浮钮",
            "devtools_autohide": "跳转时自动隐藏 DevTools",
            "haptics": "触感反馈",
            "customize_toolbar": "自定义工具栏",
            "start_page": "起始页",
            "choose_bg": "选择自定义背景",
            "remove_bg": "移除自定义背景",
            "search_section": "搜索",
            "search_engine": "搜索引擎",
            "search_suggestions": "搜索建议",
            "privacy_security": "隐私与安全",
            "faceid_private": "面容 ID 锁定无痕页",
            "autoclear_exit": "退出时自动清除数据",
            "doh_label": "安全 DNS (DoH)",
            "test_doh": "测试 DoH 解析",
            "clear_all_data": "清除所有浏览数据",
            "backup_section": "备份与配置迁移",
            "export_config": "导出配置 (JSON)",
            "restore_config": "从 JSON 恢复配置",
            "about": "关于",
            "developer": "开发者",
            "support": "技术支持",
            "bundle_id": "应用标识",
            "version": "版本",
            "scan_qr": "扫一扫",
            "paste_go": "粘贴并访问",
            "copy_url": "复制链接",
            "qr_code": "二维码",
            "search_open_tabs": "搜索已打开的标签页",
            "exit_split": "退出分屏",
            "swap": "交换左右",
            "pc_mode_on": "桌面模式已开",
            "pc_mode": "桌面模式",
            "add_favorite": "添加"
        ]
    ]
}
