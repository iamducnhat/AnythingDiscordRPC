# AnythingDiscordRPC

[English](README.md) · **Tiếng Việt**

Bạn chọn nội dung hiển thị trên hồ sơ Discord ngay từ thanh menu của Mac. Lần đầu mở AnythingDiscordRPC, danh sách gói trống và ứng dụng chưa chia sẻ gì. Bạn nhập một tệp `.discordrpc` để tạo thẻ rồi tự bật **Share on Discord** khi muốn bạn bè nhìn thấy.

<picture>
  <source media="(max-width: 600px)" srcset="./Documentation/presence-stack.svg">
  <img src="./Documentation/presence.svg" width="100%" alt="Cửa sổ RPC Packages trống lúc mới mở. Sau khi nhập Studio và bật chia sẻ, Discord có thể hiện hai dòng bạn đã viết.">
</picture>

*Lần mở đầu tiên và thẻ mẫu tạo từ [Studio](Examples/Studio.discordrpc).*

## Tạo thẻ đầu tiên

1. Trên máy Mac chạy macOS 14 trở lên, [dựng ứng dụng](#dựng-ứng-dụng) rồi mở Discord bản desktop.
2. Tải tệp gốc của [Studio](Examples/Studio.discordrpc) và mở bằng trình soạn thảo văn bản. Thay `PASTE_YOUR_DISCORD_APPLICATION_ID_HERE` bằng **Application ID** dạng số của bạn từ [Discord Developer Portal](https://discord.com/developers/applications). Giữ dấu ngoặc kép. Đừng điền bot token hay client secret.
3. Viết hai dòng bạn muốn chia sẻ vào `details` và `state` rồi lưu tệp với đuôi `.discordrpc`.
4. Mở tệp trong Finder hoặc chọn **Manage RPC… → Import RPC Package…** trên thanh menu. Chọn **Studio** rồi bật **Share on Discord**.

Để đổi nội dung, sửa tệp, nhập lại và chọn **Replace**. Nếu muốn xem lại trước khi bạn bè thấy thay đổi, hãy tắt chia sẻ trước. Dùng **Export RPC Package…** để lưu một bản sao kèm các lựa chọn hiện tại.

## Ứng dụng lưu những gì?

Gói vừa nhập chưa chia sẻ gì. Khi bạn bật một gói, lần sau mở lại ứng dụng sẽ tiếp tục chia sẻ gói đó. Chọn **Stop All Sharing** để tắt tất cả. Nếu hai gói dùng chung Application ID, bật gói này sẽ tắt gói kia. Discord quyết định số thẻ hiển thị.

Mỗi bundle ID có thư viện riêng tại `~/Library/Application Support/AnythingDiscordRPC/Libraries/<bundle-id>/Profiles.json`. Tệp `Profiles.json` dùng chung của các bản cũ vẫn nằm nguyên chỗ cũ. Muốn dùng lại gói nào, bạn nhập tệp `.discordrpc` tương ứng rồi chọn có chia sẻ hay không.

## Các ví dụ tùy chọn

[Các tệp mẫu](Examples/) chỉ nằm trong kho mã nguồn. Ứng dụng không cài sẵn gói nào. Bạn có thể [tự viết gói](Documentation/Notes.vi.md) hoặc xem cách một gói đọc dữ liệu từ ứng dụng khác. Trước khi nhập, hãy kiểm tra nguồn dữ liệu và địa chỉ HTTPS mà gói sử dụng. macOS có thể hỏi quyền Automation.

AnythingDiscordRPC gửi trạng thái qua IPC tới Discord trên máy. Bạn chọn người có thể xem trong [cài đặt quyền riêng tư của Discord](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ).

## Dựng ứng dụng

Mở [AnythingDiscordRPC.xcodeproj](AnythingDiscordRPC.xcodeproj) bằng Xcode 27, chọn **AnythingDiscordRPC → My Mac** rồi chọn **Product → Run**. Bạn cũng có thể dựng ứng dụng và chạy kiểm thử từ thư mục dự án.

```sh
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' build
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' test
```

Bản dựng mặc định dùng chữ ký ad hoc. Nếu bạn muốn dùng tiện ích Safari, xem [cách ký và cấp quyền](Documentation/Notes.vi.md#gói-chesscom).

Giữ cấu hình **Testing** của scheme khi kiểm thử để ứng dụng không bật lại các gói đã lưu. Nếu sửa [project.yml](project.yml), chạy `xcodegen generate` để cập nhật dự án Xcode.

[Định dạng gói và ghi chú kỹ thuật](Documentation/Notes.vi.md) · [Các ví dụ](Examples/)
