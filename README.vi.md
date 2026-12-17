# AnythingDiscordRPC

[English](README.md) · **Tiếng Việt**

Chọn nội dung bạn bè thấy trên hồ sơ Discord ngay từ thanh menu của Mac. Mỗi gói `.discordrpc` mô tả một thẻ Rich Presence. Bạn có thể tự viết hai dòng trạng thái hoặc để thẻ cập nhật theo ứng dụng đang dùng.

<picture>
  <source media="(max-width: 600px)" srcset="./Documentation/presence-stack.svg">
  <img src="./Documentation/presence.svg" width="100%" alt="Hai thẻ Discord minh họa. Codex hiện tên model và số token. Chess.com hiện thế cờ.">
</picture>

*Minh họa hai gói [Codex](Examples/Codex.discordrpc) và [Chess.com](Examples/Chess.com.discordrpc) bằng dữ liệu mẫu.*

## Thử đổi giữa hai thẻ

Trên máy Mac chạy macOS 14 trở lên, [dựng ứng dụng](#dựng-ứng-dụng) rồi mở Discord bản desktop. Hai gói sau chỉ dùng nội dung bạn viết trong tệp.

| Gói | Dòng thứ nhất | Dòng thứ hai |
| --- | --- | --- |
| [Studio](Examples/Studio.discordrpc) | Drawing a village in code | Adding lights to the windows |
| [Chess](Examples/Chess.discordrpc) | Studying chess | Rook and pawn endings |

1. Tải tệp gốc của cả hai gói. Thay `PASTE_YOUR_DISCORD_APPLICATION_ID_HERE` trong mỗi tệp bằng cùng một **Application ID** dạng số từ [Discord Developer Portal](https://discord.com/developers/applications). Giữ dấu ngoặc kép. Đừng điền bot token hay client secret.
2. Mở từng tệp trong Finder hoặc chọn **Manage RPC… → Import RPC Package…** trên thanh menu.
3. Bật **Share on Discord** cho **Studio** rồi bật cho **Chess**. Vì hai gói dùng chung ID, thẻ vừa bật sẽ thay thẻ trước. Bạn có thể bật cùng lúc nhiều gói có ID khác nhau. Discord quyết định số thẻ hiển thị.
4. Chọn **Stop All Sharing** để dừng tất cả. Nếu bạn thoát khi còn gói đang bật, ứng dụng sẽ chia sẻ tiếp khi mở lại.

Để đổi nội dung, sửa `details` và `state`, nhập lại tệp rồi chọn **Replace**. Dùng **Export RPC Package…** để mang gói cùng các lựa chọn hiện tại sang máy khác.

## Thông tin từng gói chia sẻ

- **[Codex](Examples/Codex.discordrpc)** đọc nhật ký phiên trên máy. Thẻ có thể hiện hoạt động, tên model, số token và thời gian. Nội dung trò chuyện, kết quả công cụ, đường dẫn và tên dự án được giữ trên máy.
- **Chess.com** kiểm tra tab đang chọn trong [Safari](Examples/Chess.com.discordrpc) hoặc [Chrome](Examples/Chess.com%20-%20Chrome.discordrpc). Để hiện ảnh bàn cờ, gói đưa vị trí các quân vào URL ảnh của [ChessVG](https://chessvg.com/board-image-api). Thế cờ có thể đến từ URL của tab hoặc tiện ích **RPC Board Reader** trên Safari. Thẻ không chứa link hay mã ván đấu.
- **[Apple Music](Examples/Apple%20Music.discordrpc)** hiện tên bài, nghệ sĩ và tiến độ. Gói tra bìa đĩa và liên kết trong danh mục của Apple. Chọn **Song title** hoặc **Artist name** cho dòng trạng thái ngắn.

Hãy xem nguồn dữ liệu trước khi nhập gói, nhất là khi thay gói đang bật. macOS có thể hỏi quyền Automation. Ứng dụng lưu các gói ở `~/Library/Application Support/AnythingDiscordRPC/Profiles.json` và gửi trạng thái qua IPC tới Discord trên máy. Bạn chọn người có thể xem trong [cài đặt quyền riêng tư của Discord](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ).

Nếu đang dùng bản khác, hãy tắt chia sẻ và thoát bản đó trước khi mở bản này. Cả hai bản dùng chung tệp cấu hình.

## Dựng ứng dụng

Mở [AnythingDiscordRPC.xcodeproj](AnythingDiscordRPC.xcodeproj) bằng Xcode 27 và chọn **AnythingDiscordRPC → My Mac**. Từ thư mục dự án, bạn cũng có thể chạy hai lệnh sau để dựng app và chạy kiểm thử.

```sh
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' build
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' test
```

Bản dựng mặc định dùng chữ ký ad hoc. Để dùng tiện ích Safari, đặt `RPC_BUNDLE_IDENTIFIER` riêng, ký ứng dụng và tiện ích bằng cùng một Apple team và cấu hình [App Group](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) dùng chung khớp với `RPC_APP_GROUP_IDENTIFIER`. Vào **Manage RPC… → Chess.com → Safari Extension Settings…**, bật **RPC Board Reader** và cho phép trên `chess.com`.

Giữ cấu hình **Testing** của scheme khi kiểm thử để ứng dụng không bật lại các gói đã lưu. Nếu sửa [project.yml](project.yml), chạy `xcodegen generate` để cập nhật Xcode project.

[Định dạng gói và ghi chú kỹ thuật](Documentation/Notes.vi.md) · [Tích hợp Codex](Integrations/CodexPresence/README.md) · [Các gói mẫu](Examples/)
