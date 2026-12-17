# AnythingDiscordRPC

[English](README.md) · **Tiếng Việt**

Từ thanh menu trên Mac, bạn có thể chọn nội dung bạn bè thấy trên hồ sơ Discord. Mỗi tệp `.discordrpc` là một thẻ Rich Presence. Bạn tự viết nội dung hoặc để thẻ cập nhật theo ứng dụng đang dùng.

<picture>
  <source media="(max-width: 600px)" srcset="./Documentation/presence-stack.svg">
  <img src="./Documentation/presence.svg" width="100%" alt="Hai thẻ Discord dùng dữ liệu mẫu. Codex hiện tên mô hình và số token. Chess.com hiện thế cờ trên bàn cờ xanh.">
</picture>

*Minh họa hai gói [Codex](Integrations/CodexPresence/README.md) và [Chess.com trên Discord](Documentation/Notes.vi.md#gói-chesscom).*

## Chess.com trên Discord

[Tải cho Safari](https://github.com/iamducnhat/AnythingDiscordRPC/releases/download/chess-com-v1.0.0/Chess.com-Safari.discordrpc) · [Tải cho Chrome](https://github.com/iamducnhat/AnythingDiscordRPC/releases/download/chess-com-v1.0.0/Chess.com-Chrome.discordrpc) · [Cách hiện bàn cờ](Documentation/Notes.vi.md#gói-chesscom)

Khi bạn chọn tab đang chơi hoặc phân tích một ván cờ, bạn bè sẽ thấy **Playing Chess.com**. Trên Safari, tiện ích **RPC Board Reader** có thể cập nhật ảnh theo từng nước đi. Trên Chrome, ảnh chỉ thay đổi khi thế cờ trong tham số `fen` của đường dẫn thay đổi. Nếu không đọc được thế cờ, thẻ chỉ hiện tên Chess.com.

Đường dẫn ảnh [ChessVG](https://chessvg.com/board-image-api) chứa vị trí các quân. Đường dẫn trang và mã ván đấu được giữ trên máy bạn.

## Bắt đầu chia sẻ

1. Trên máy Mac chạy macOS 14 trở lên, [dựng AnythingDiscordRPC](#dựng-ứng-dụng) rồi mở Discord bản desktop.
2. Mở tệp `.discordrpc` trong Finder hoặc chọn **Manage RPC… → Import RPC Package…** trên thanh menu. Kiểm tra nguồn dữ liệu trước khi nhập gói. macOS có thể hỏi quyền Automation.
3. Chọn gói rồi bật **Share on Discord**. Nếu dùng Safari, chọn **Chess.com**. Nếu dùng Chrome, chọn **Chess.com (Chrome)**.
4. Khi muốn dừng, tắt công tắc của gói hoặc chọn **Stop All Sharing**. Nếu bạn thoát ứng dụng khi còn gói đang bật, lần mở sau ứng dụng sẽ tiếp tục chia sẻ.

Hai gói Chess.com dùng chung một Application ID nên bật gói này sẽ tắt gói kia. Các gói có ID khác nhau có thể chạy cùng lúc. Discord quyết định số thẻ hiển thị.

## Các gói khác

- [Codex](Examples/Codex.discordrpc) đọc nhật ký phiên trên máy. Thẻ có thể hiện hoạt động, tên mô hình, số token và thời gian đã trôi qua. Nội dung trò chuyện, kết quả công cụ, đường dẫn và tên dự án được giữ trên máy. [Cách tính số token](Documentation/Notes.vi.md#gói-codex)
- [Apple Music](Examples/Apple%20Music.discordrpc) hiện tên bài, nghệ sĩ và tiến độ. Gói tra bìa đĩa và liên kết trong danh mục của Apple. Chọn **Song title** hoặc **Artist name** cho dòng trạng thái ngắn.
- [Studio](Examples/Studio.discordrpc) và [Chess](Examples/Chess.discordrpc) chỉ hiện hai dòng có sẵn. Gói Chess luôn ghi “Studying chess” và “Rook and pawn endings”. Để theo dõi tab trình duyệt, chọn [gói Chess.com](#chesscom-trên-discord).

Để thử chuyển giữa hai thẻ cố định, tải tệp gốc của Studio và Chess. Trong cả hai tệp, thay `PASTE_YOUR_DISCORD_APPLICATION_ID_HERE` bằng cùng một **Application ID** dạng số từ [Discord Developer Portal](https://discord.com/developers/applications). Giữ dấu ngoặc kép. Đừng điền bot token hay client secret. Bật Studio rồi bật Chess để đổi thẻ.

Bạn có thể sửa `details` và `state`, nhập lại tệp rồi chọn **Replace**. Dùng **Export RPC Package…** để mang gói cùng các lựa chọn hiện tại sang máy khác.

## Quyền riêng tư

Ứng dụng lưu các gói ở `~/Library/Application Support/AnythingDiscordRPC/Profiles.json` và gửi trạng thái qua IPC tới Discord trên máy. Bạn chọn người có thể xem trong [cài đặt quyền riêng tư của Discord](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ).

Nếu đang dùng bản khác, hãy tắt chia sẻ và thoát bản đó trước khi mở bản này. Cả hai bản dùng chung tệp cấu hình.

## Dựng ứng dụng

Mở [AnythingDiscordRPC.xcodeproj](AnythingDiscordRPC.xcodeproj) bằng Xcode 27, chọn **AnythingDiscordRPC → My Mac** rồi chọn **Product → Run**. Bạn cũng có thể dựng ứng dụng và chạy kiểm thử từ thư mục dự án.

```sh
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' build
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' test
```

Bản dựng mặc định dùng chữ ký ad hoc. Để dùng tiện ích Safari, đặt `RPC_BUNDLE_IDENTIFIER` riêng và ký ứng dụng cùng tiện ích bằng một Apple team. Cả hai cần dùng chung [App Group](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) khớp với `RPC_APP_GROUP_IDENTIFIER`. Sau đó [bật tiện ích trong Safari](Documentation/Notes.vi.md#gói-chesscom).

Giữ cấu hình **Testing** của scheme khi kiểm thử để ứng dụng không bật lại các gói đã lưu. Nếu sửa [project.yml](project.yml), chạy `xcodegen generate` để cập nhật dự án Xcode.

[Định dạng gói và ghi chú kỹ thuật](Documentation/Notes.vi.md) · [Tích hợp Codex](Integrations/CodexPresence/README.md) · [Các gói mẫu](Examples/)
