const blue = '#1453a5';
const ignoreMessage = 'Nếu bạn không thực hiện yêu cầu này, hãy bỏ qua email.';
const linkMessages = {
  resetPassword: {
    title: 'Đặt lại mật khẩu',
    description: 'Mở trang tài khoản Classmate để chọn mật khẩu mới.',
  },
  verifyEmail: {
    title: 'Xác minh email',
    description: 'Xác nhận địa chỉ này để hoàn tất xác minh tài khoản Classmate.',
  },
};

function escapeHTML(value) {
  const entities = {'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'};
  return value.replace(/[&<>"']/g, character => entities[character]);
}

function layout(title, description, content) {
  return `<!doctype html>
<html lang="vi">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${title} · Classmate</title>
</head>
<body style="margin:0;padding:0;background-color:#eef3fa;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" bgcolor="#eef3fa">
    <tr><td align="center" style="padding:24px 12px;">
      <table role="presentation" width="100%" cellpadding="0" cellspacing="0" bgcolor="#ffffff" style="max-width:500px;border:1px solid #d9e3f1;border-collapse:separate;border-radius:22px;font-family:Arial,sans-serif;">
        <tr><td bgcolor="#123973" style="padding:18px 24px;border-radius:21px 21px 0 0;background-image:linear-gradient(115deg,#102d59,#185bb4);">
          <table role="presentation" cellpadding="0" cellspacing="0">
            <tr>
              <td aria-hidden="true" align="center" width="32" height="32" bgcolor="#dceaff" style="border-radius:9px;color:#123973;font-size:18px;font-weight:bold;line-height:32px;">C</td>
              <td style="padding-left:12px;color:#ffffff;font-size:17px;font-weight:bold;letter-spacing:.4px;">Classmate</td>
            </tr>
          </table>
        </td></tr>
        <tr><td style="padding:26px 24px 22px;color:#142947;">
          <h1 style="margin:0 0 10px;font-size:27px;line-height:1.2;">${title}</h1>
          <p style="margin:0 0 22px;color:#455b76;font-size:15px;line-height:1.55;">${description}</p>
          ${content}
        </td></tr>
        <tr><td bgcolor="#f6f8fc" style="padding:14px 24px;border-top:1px solid #e1e8f3;border-radius:0 0 21px 21px;color:#4e6179;font-size:12px;line-height:1.55;">${ignoreMessage}</td></tr>
      </table>
    </td></tr>
  </table>
</body>
</html>`;
}

export function formatAccountEmail(message) {
  if (message.kind === 'otp' || message.kind === 'registration') {
    const registering = message.kind === 'registration';
    const title = registering ? 'Mã xác nhận đăng ký' : 'Mã đăng nhập';
    const description = registering
      ? 'Nhập mã 6 số dưới đây vào Classmate để xác nhận email và tạo tài khoản.'
      : 'Nhập mã 6 số dưới đây vào Classmate để đăng nhập.';
    const expiry = 'Mã có hiệu lực 5 phút';
    const instructions = 'Chỉ dùng một lần và không chia sẻ mã.';
    const code = escapeHTML(message.code);
    return {
      subject: `${title} Classmate`,
      text: `${description}\n\n${message.code}\n\n${expiry}. ${instructions}\n\n${ignoreMessage}`,
      html: layout(title, description, `
          <p style="margin:0;padding:18px 12px;border:1px solid #cddff9;border-radius:13px;background-color:#edf4ff;color:#123973;text-align:center;font-family:Consolas,monospace;font-size:36px;font-weight:bold;letter-spacing:5px;line-height:1.25;">${code}</p>
          <p style="margin:12px 0 4px;color:#123973;font-size:13px;font-weight:bold;line-height:1.5;">${expiry}</p>
          <p style="margin:0;color:#4e6179;font-size:13px;line-height:1.5;">${instructions}</p>`),
    };
  }

  const {title, description} = linkMessages[message.kind];
  const {link} = message;
  const url = new URL(link);
  if (url.protocol !== 'https:' && url.protocol !== 'http:') {
    throw new Error('Account emails require an HTTP or HTTPS action link.');
  }
  const href = escapeHTML(link);
  return {
    subject: `${title} Classmate`,
    text: `${description}\n\n${link}\n\n${ignoreMessage}`,
    html: layout(title, description, `
          <p style="margin:0 0 16px;">
            <a href="${href}" style="display:block;padding:13px 18px;border-radius:11px;background-color:${blue};color:#ffffff;text-align:center;font-size:15px;font-weight:bold;line-height:1.4;text-decoration:none;">${title}</a>
          </p>
          <div style="padding:12px 14px;border-radius:10px;background-color:#f3f6fb;">
            <p style="margin:0 0 6px;color:#4e6179;font-size:12px;line-height:1.5;">Nếu nút không mở được, hãy sao chép liên kết này.</p>
            <p style="margin:0;color:#28518a;font-size:12px;line-height:1.55;word-break:break-all;">${href}</p>
          </div>`),
  };
}
