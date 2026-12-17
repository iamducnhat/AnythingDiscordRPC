# Định dạng gói và ghi chú kỹ thuật

[AnythingDiscordRPC](../README.vi.md) · [English technical notes](Notes.md) · [Hướng dẫn gói bằng tiếng Anh](../Examples/README.md)

## Định dạng gói

- Các trường bắt buộc là `version`, `name`, `applicationID` (chuỗi chữ số) và `source`. Gói phiên bản `2` có thể khai báo `options`. App tiếp tục đọc gói phiên bản `1`. Dùng `static` cho nội dung có sẵn hoặc `automation` cho dữ liệu đọc từ một ứng dụng macOS. Gói Codex dùng `localState` để đọc nhật ký phiên trên máy.
- `details` và `state` là hai dòng nội dung. `activityType` nhận `playing`, `listening`, `watching` hoặc `competing`.
- `statusDisplay` chọn nội dung dòng trạng thái ngắn bằng `name`, `details` hoặc `state`. Dùng `detailsURL` và `stateURL` để đặt liên kết HTTPS cho các dòng tương ứng.
- `displayName` đổi tên hiển thị trên Rich Presence. `largeImageURL` và `smallImageURL` nhận URL HTTPS công khai trực tiếp đến ảnh. Nếu bạn đã tải ảnh lên Developer Portal, dùng `largeImageKey` hoặc `smallImageKey` tương ứng. Mỗi ảnh chọn một cách. `largeImageText` và `smallImageText` là chữ khi rê chuột. `buttons` chứa tối đa hai nút, mỗi nút có `label` và URL HTTPS.
- Mỗi mục `options` có `id`, `title`, `defaultChoice` và `choices`, kèm `help` nếu cần. Mỗi lựa chọn khai báo `id`, `title` và `changes`. Các trường có thể thay đổi gồm `activityType`, `statusDisplay`, `displayName`, `details`, `state`, `includeTrackTimestamps` và `pauseBehavior`. Mỗi trường do một mục tuỳ chọn điều khiển. Xem cấu trúc trong [gói Apple Music](../Examples/Apple%20Music.discordrpc).

Với nguồn `automation`, gói khai báo `bundleIdentifier` của ứng dụng và các thuộc tính Apple Events chỉ đọc trong `fields`. Tên trường do gói đặt và dùng trực tiếp trong các mẫu như `{title}`. Gói có thể khai báo một thuộc tính trạng thái cùng `activeValues` và `idleValues`, và các thuộc tính thời lượng và vị trí để dựng tiến độ. `artworkLookup` là phần tùy chọn để tra HTTPS, đối chiếu các trường đã khai báo rồi dùng URL ảnh trong kết quả. Ứng dụng không thực thi mã từ gói.

Mỗi bundle ID có một thư viện riêng tại `~/Library/Application Support/AnythingDiscordRPC/Libraries/<bundle-id>/Profiles.json`. Dữ liệu hoạt động đi trực tiếp đến tiến trình Discord cục bộ qua IPC. Discord quản lý hiển thị, phạm vi chia sẻ và lịch sử hoạt động.

## Gói Apple Music

Nạp [Apple Music.discordrpc](../Examples/Apple%20Music.discordrpc), rồi mở **Manage RPC… → Apple Music → Show in Discord status** để chọn **Song title** hoặc **Artist name**. Tuỳ chọn đổi dòng trạng thái ngắn dưới tên Discord. Thẻ đầy đủ hiển thị tên bài, nghệ sĩ, bìa album hoặc single và tiến độ. [Application ID công khai trong mã nguồn NextFire](https://github.com/NextFire/apple-music-discord-rpc/blob/main/music-rpc.ts).

Gói đối chiếu tên bài, nghệ sĩ và album với danh mục Apple. Khi có kết quả khớp, app ưu tiên bìa 1024 × 1024 có sẵn trên CDN Apple và dùng ảnh gốc nếu bản lớn không tải được. Bấm bìa để mở album hoặc single, bấm tên bài để mở bài, và bấm tên nghệ sĩ để mở trang nghệ sĩ nếu Apple cung cấp liên kết. Trong lúc tìm bìa hoặc khi không có bìa, app gửi tên bài và tiến độ mà không kèm ảnh. Mặc định app gỡ trạng thái khi tạm dừng hoặc dừng Music. [Apple iTunes Search API](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/UnderstandingSearchResults.html), [Discord Activity Assets](https://docs.discord.com/developers/events/gateway-events#activity-object-activity-assets).

Khi danh mục có liên kết bài hát, thẻ có nút **Open in Apple Music**. Discord hiển thị nút Rich Presence cho những người khác xem hồ sơ. [Discord Rich Presence buttons](https://discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence#setting-buttons).

## Gói Chess.com

Đây là hai ví dụ tùy chọn trong kho mã nguồn. Bạn chỉ cần tải tệp gốc của trình duyệt mình dùng. [Hướng dẫn tiếng Anh](Chess.com.md)

Mở Discord và AnythingDiscordRPC. Chọn **Manage RPC… → Import RPC Package…** rồi nhập tệp của trình duyệt bạn dùng. Chọn **Chess.com** cho [Safari](../Examples/Chess.com.discordrpc) hoặc **Chess.com (Chrome)** cho [Chrome](../Examples/Chess.com%20-%20Chrome.discordrpc), rồi bật **Share on Discord**. Cả hai gói đã có sẵn Application ID. Khi macOS hỏi quyền Automation, cho phép ứng dụng đọc tab đang chọn của trình duyệt.

Trên Safari, để ảnh cập nhật theo nước đi, hãy đặt `RPC_BUNDLE_IDENTIFIER` riêng, ký ứng dụng và tiện ích bằng cùng một Apple team, rồi cấp cho cả hai [App Group](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) khớp với `RPC_APP_GROUP_IDENTIFIER`. Trong **Manage RPC…**, chọn **Chess.com** rồi bấm **Safari Extension Settings…** ở mục **Live board**. Bật **RPC Board Reader** và cho phép đọc `chess.com`. Giữ bàn cờ trong tầm nhìn ở tab đang chọn.

Tiện ích lưu mã băm của đường dẫn, vị trí các quân và thời điểm đọc ở vùng lưu trữ chung trên máy. Ứng dụng chỉ nhận dữ liệu khớp với trang đang mở và còn mới trong vòng 12 giây. Tiện ích bỏ qua tab duyệt riêng tư. Quyền Automation vẫn cho phép ứng dụng đọc đường dẫn của tab, nên hãy tắt chia sẻ nếu bạn muốn giữ kín hoạt động.

Chrome chỉ lấy được thế cờ từ tham số `fen` trong đường dẫn. Safari cũng dùng cách này nếu chưa đọc được bàn cờ. Trên trang chơi, phân tích hoặc giải đố mà gói nhận diện được, dòng **Sharing on Discord · image unavailable** nghĩa là ứng dụng đã gửi tên Chess.com và bỏ ảnh. Nếu thấy **Waiting for source activity**, hãy kiểm tra lại gói trình duyệt và tab đang chọn. Trang chủ và trang tin tức không kích hoạt thẻ.

Đường dẫn ảnh [ChessVG](https://chessvg.com/board-image-api) chứa vị trí các quân để dựng bàn cờ xanh và kem với bộ quân Staunty. Thẻ Discord không chứa đường dẫn trang, mã ván đấu hay các trường còn lại của FEN. AnythingDiscordRPC hoạt động độc lập với Chess.com.

[Tiện ích Safari của Apple](https://developer.apple.com/documentation/safariservices/building-a-safari-app-extension) · [Hướng dẫn tích hợp của Chess.com](https://support.chess.com/en/articles/9650547-what-is-the-pubapi-and-how-do-i-use-it)

## Gói Codex

[Codex.discordrpc](../Examples/Codex.discordrpc) dùng trình đọc Swift tích hợp để phát hiện hoạt động của Codex Desktop và CLI trong thư mục `sessions` của Codex. Discord dùng tên **Codex** cho trạng thái ngắn. Trên thẻ chi tiết, trạng thái như **Thinking** nằm ở dòng trên. Dòng dưới hiện model vừa hoạt động và token của model đó. Khi yên, dòng này luân phiên giữa các model đã dùng, mỗi model sáu giây. Rê chuột lên logo để xem tổng token trong phiên chia sẻ. Đồng hồ bắt đầu từ lần đầu ghi nhận token và tiếp tục chạy khi trạng thái về **Ready**. Nội dung chat, câu lệnh, kết quả tool, tên project và đường dẫn được giữ tại máy. [Tài liệu tích hợp Codex](../Integrations/CodexPresence/README.md), [codex-rpc](https://github.com/SSHdotCodes/codex-rpc).

Bạn có thể bật nhiều gói trong **Manage RPC…** khi chúng có Application ID khác nhau. Nếu hai gói dùng cùng ID, chẳng hạn Chess.com trên Safari và Chrome, app dùng gói vừa bật. Mỗi activity dùng một tiến trình Swift riêng để Discord nhận PID riêng qua IPC. Discord chọn một activity cho dòng trạng thái ngắn dưới tên người dùng. Discord có thể chỉ hiển thị một thẻ **Playing**. Chess.com dùng **Playing**, Apple Music dùng **Listening** và Codex dùng **Watching**. Mở phần **Activity** trong hồ sơ Discord để xem các thẻ cùng lúc.

## Gói kiểm thử Apple Music

Gói [Apple Music.discordrpc](../Tests/Fixtures/Apple%20Music.discordrpc) đi qua cùng luồng nạp gói và chứa Application ID công khai từ [ví dụ chính thức của Discord](https://github.com/discord/discord-rpc/blob/master/examples/send-presence/send-presence.c). Gói dùng nguồn chung `automation` với các thuộc tính của Music được khai báo trong file. macOS cấp quyền **Automation** khi package đọc ứng dụng Music. Các placeholder hỗ trợ gồm `{title}`, `{artist}`, `{album}` và `{status}`. Đặt `includeTrackTimestamps` để hiển thị tiến độ và `pauseBehavior` thành `clear` hoặc `showPaused` để kiểm tra tạm dừng.

## Tài liệu kỹ thuật

- Menu dùng AppKit `NSStatusItem` và tiến trình dùng `LSUIElement`. Cửa sổ quản lý kết hợp `NSWindowController` với `NavigationSplitView` của SwiftUI. Giao diện chọn file dùng `NSOpenPanel` và `NSSavePanel`. **Open at Login** dùng `SMAppService.mainApp`. [Apple HIG về menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar), [Apple HIG về split view](https://developer.apple.com/design/human-interface-guidelines/split-views), [ServiceManagement](https://developer.apple.com/documentation/servicemanagement/smappservice).
- Nguồn Automation dùng Apple Events chỉ đọc gửi tới phiên ứng dụng đang chạy. Gói khai báo các thuộc tính từ scripting dictionary của ứng dụng. App dùng quyền Automation của macOS với thông báo giải thích mục đích. [Apple Events entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.automation.apple-events), [NSAppleEventDescriptor](https://developer.apple.com/documentation/foundation/nsappleeventdescriptor), [AESendMessage](https://developer.apple.com/documentation/coreservices/1442994-aesendmessage), [MusicKit SystemMusicPlayer](https://developer.apple.com/documentation/musickit/systemmusicplayer).
- Icon dùng một lớp SVG, nền mặc định Discord Blurple `#5865F2` và một nền tối cho Dark. Mũi tên menu bar là SF Symbol đơn sắc do hệ thống tô màu. [Apple Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer), [Apple HIG về app icon](https://developer.apple.com/design/human-interface-guidelines/app-icons), [Discord Brand Guidelines](https://discord.com/branding).
- Discord công bố giao thức IPC cục bộ cho native app. Dự án dùng lệnh `SET_ACTIVITY` qua socket của Discord desktop với Application ID. Đường tích hợp Social SDK là lựa chọn của Discord cho dự án cần thêm tính năng xã hội. [Discord RPC](https://docs.discord.com/developers/topics/rpc), [Rich Presence without authentication](https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence#rich-presence-without-authentication), [Discord Activity Privacy](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ).
- Target dùng Hardened Runtime và quyền Apple Events. Bản build mặc định dùng ký ad hoc, còn tiện ích Safari cần chữ ký phù hợp để xuất hiện trong Extensions. Để phân phối tiện ích ngoài Mac App Store, ký cả app và tiện ích bằng Developer ID rồi notarize gói. [Apple về chạy Safari App Extension](https://developer.apple.com/documentation/safariservices/building-a-safari-app-extension), [Apple về notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
- Tham chiếu mẫu RPC của Music Presence qua fork thư viện do tác giả công bố. Các trường Discord được ánh xạ trong lớp IPC Swift của dự án. [Thư viện Music Presence sử dụng](https://github.com/ungive/discord-music-presence/blob/master/LICENSE.md), [ungive/discord-rpc serialization](https://github.com/ungive/discord-rpc/blob/master/src/serialization.cpp), [Apple Uniform Type Identifiers](https://developer.apple.com/documentation/uniformtypeidentifiers/defining-file-and-data-types-for-your-app).
