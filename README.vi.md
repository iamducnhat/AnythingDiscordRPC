# AnythingDiscordRPC

[English](README.md) · **Tiếng Việt**

Tự làm thẻ hoạt động Discord trên Mac. Bạn viết nội dung, thêm ảnh và gắn liên kết đến dự án mình đang làm. Muốn đổi thẻ trong lúc làm việc, hãy tạo sẵn vài lựa chọn trên thanh menu hoặc để ứng dụng tự cập nhật thẻ theo dữ liệu trên máy.

**Lần đầu mở, thư viện trống.** Bạn nhập tệp `.discordrpc` rồi bật **Share on Discord** khi muốn chia sẻ.

<picture>
  <source media="(max-width: 600px)" srcset="./Documentation/presence-stack.svg">
  <img src="./Documentation/presence.svg" width="100%" alt="Gói Studio Modes khi chọn Preview. Thẻ hiện Animation preview, The last train home và Loop 03. Chọn Line 1 để dùng The last train home làm trạng thái ngắn.">
</picture>

*Minh họa sau khi nhập [Studio Modes](Examples/Studio-Modes.discordrpc). Chuyển từ **Drawing** sang **Preview** trong Manage RPC, thẻ sẽ đổi từ Playing sang Watching.*

## Đổi hoạt động trong cùng một thẻ

1. Trên Mac chạy macOS 14 trở lên, [dựng ứng dụng](#dựng-ứng-dụng) rồi mở Discord bản máy tính.
2. Tải [tệp gốc Studio Modes](Examples/Studio-Modes.discordrpc) và mở bằng trình soạn thảo văn bản. Thay `PASTE_YOUR_DISCORD_APPLICATION_ID_HERE` bằng **Application ID** dạng số của bạn trên [Discord Developer Portal](https://discord.com/developers/applications). Giữ dấu ngoặc kép. Đừng điền bot token hay client secret.
3. Trên thanh menu, chọn **Manage RPC… → Import RPC Package…**. Mở tệp rồi chọn **Studio Modes**.
4. Trong mục **Display**, chọn **Preview** ở phần **Scene**. Thử chuyển **Short status** từ **Line 1** sang **Line 2**. Dòng dưới tên bạn sẽ đổi từ “The last train home” thành “Loop 03”. Trên thẻ vẫn có cả hai dòng.
5. Bật **Share on Discord** để bạn bè thấy thẻ. Trong lúc chia sẻ, bạn vẫn đổi được cả hai lựa chọn.

Muốn thay nội dung bằng lời của mình, bạn sửa `title` và `changes` trong từng lựa chọn rồi nhập lại tệp. Giữ nguyên ID của các lựa chọn. Khi bạn bấm **Replace**, ứng dụng giữ lại những lựa chọn còn dùng được và cả trạng thái chia sẻ. Nếu muốn xem lại trước, hãy tắt chia sẻ. **Export RPC Package…** lưu một bản sao với các lựa chọn hiện tại làm mặc định.

## Còn tùy chỉnh được gì?

| Bạn muốn làm gì? | Bắt đầu từ đâu? |
| --- | --- |
| Tạo một thẻ đơn giản | Sửa hai dòng chữ trong [Studio](Examples/Studio.discordrpc). |
| Thêm hình và liên kết | Đặt ảnh lớn, biểu tượng nhỏ và chú thích cho từng ảnh. Gắn liên kết vào từng dòng chữ hoặc thêm tối đa hai [nút](Documentation/Notes.vi.md#định-dạng-gói). |
| Đổi loại hoạt động trong cùng một gói | Dùng [tùy chọn của phiên bản 2](Documentation/Notes.vi.md#tự-đặt-lựa-chọn-trong-ứng-dụng) để chuyển giữa Playing, Listening, Watching và Competing. Bạn tự đặt những mục sẽ hiện trong ứng dụng. |
| Để thẻ tự cập nhật | Đọc dữ liệu từ ứng dụng Mac có hỗ trợ Apple Events hoặc từ [tệp JSON trên máy](Documentation/Notes.vi.md#cập-nhật-từ-ứng-dụng-của-bạn). [Gói Music](Examples/Apple%20Music.discordrpc) đọc tên bài và tiến độ phát. [Gói Codex](Integrations/CodexPresence/README.md) đọc thông tin phiên làm việc. |

[Hướng dẫn viết gói](Documentation/Notes.vi.md) giải thích từng trường. [Các tệp mẫu](Examples/) chỉ nằm trong kho mã nguồn. Ứng dụng không cài sẵn gói nào.

## Chia sẻ và quyền riêng tư

Trước khi bật một gói, hãy kiểm tra nguồn dữ liệu và địa chỉ HTTPS mà gói sử dụng. Khi tìm ảnh, gói có thể gửi một số thông tin đến dịch vụ bên ngoài. macOS có thể hỏi quyền Automation. AnythingDiscordRPC gửi hoạt động đến Discord trên máy. Bạn chọn ai được xem trong [cài đặt hoạt động của Discord](https://support.discord.com/hc/en-us/articles/7931156448919-Activity-Sharing-on-Discord-FAQ).

Gói mới nhập chưa chia sẻ gì. Gói đã bật sẽ chia sẻ tiếp khi bạn mở lại ứng dụng. Nếu hai gói dùng chung Application ID, bật gói này sẽ tắt gói kia. Chọn **Stop All Sharing** để tắt tất cả.

Mỗi bundle ID có thư viện riêng tại `~/Library/Application Support/AnythingDiscordRPC/Libraries/<bundle-id>/Profiles.json`. Ứng dụng giữ nguyên tệp `Profiles.json` dùng chung của các bản trước. Muốn dùng lại gói nào, bạn nhập tệp `.discordrpc` tương ứng.

## Dựng ứng dụng

Mở [AnythingDiscordRPC.xcodeproj](AnythingDiscordRPC.xcodeproj) bằng Xcode 27, chọn **AnythingDiscordRPC → My Mac** rồi chọn **Product → Run**. Bạn cũng có thể dựng ứng dụng và chạy kiểm thử từ thư mục dự án.

```sh
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' build
xcodebuild -project AnythingDiscordRPC.xcodeproj \
  -scheme AnythingDiscordRPC -destination 'platform=macOS' test
```

Bản dựng mặc định dùng chữ ký ad hoc. Nếu muốn dùng tiện ích Safari, xem [cách ký và cấp quyền](Documentation/Notes.vi.md#quyền-trình-duyệt).

Giữ cấu hình **Testing** của scheme khi kiểm thử để ứng dụng không bật lại các gói đã lưu. Nếu sửa [project.yml](project.yml), chạy `xcodegen generate` để cập nhật dự án Xcode.

[Định dạng gói và ghi chú kỹ thuật](Documentation/Notes.vi.md) · [Các ví dụ](Examples/)
