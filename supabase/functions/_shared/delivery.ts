type Dependencies = { env: (name: string) => string | undefined; fetch: typeof fetch; now: () => number };
type Job = { id: string; lease_id: string; notification_id: string; token: string; expires_at: string; payload: Record<string, any> };
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } });
const encoder = new TextEncoder();
const base64url = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes)).replace(/=/g, '').replace(/\+/g, '-').replace(/\//g, '_');
function required(deps: Dependencies, key: string): string {
  const value = deps.env(key); if (!value) throw new Error('Delivery setup required'); return value;
}
async function rpc(deps: Dependencies, name: string, body: unknown) {
  const key = required(deps, 'SUPABASE_SERVICE_ROLE_KEY');
  const result = await deps.fetch(`${required(deps, 'SUPABASE_URL')}/rest/v1/rpc/${name}`, {
    method: 'POST', headers: { Authorization: `Bearer ${key}`, apikey: key, 'Content-Type': 'application/json' },
    body: JSON.stringify(body), signal: AbortSignal.timeout(15000),
  });
  if (!result.ok) throw new Error('Delivery database unavailable');
  const text = await result.text(); return text ? JSON.parse(text) : null;
}

// Only the messaging scope is requested; the service account never ships in the app.
export async function fcmAccess(deps: Dependencies): Promise<{ project: string; token: string }> {
  const account = JSON.parse(required(deps, 'FIREBASE_SERVICE_ACCOUNT'));
  if (!/^[a-z][a-z0-9-]{4,61}[a-z0-9]$/.test(account.project_id ?? '') ||
      !/^[^\s@]+@[^\s@]+\.gserviceaccount\.com$/.test(account.client_email ?? '')) throw new Error('Invalid Firebase service account');
  const now = Math.floor(deps.now() / 1000);
  const header = base64url(encoder.encode(JSON.stringify({ alg: 'RS256', typ: 'JWT' })));
  const payload = base64url(encoder.encode(JSON.stringify({ iss: account.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging', aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600 })));
  const pem = account.private_key.replace(/-----[A-Z ]+-----|\s/g, '');
  const key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(pem), c => c.charCodeAt(0)),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const signature = new Uint8Array(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, encoder.encode(`${header}.${payload}`)));
  const result = await deps.fetch('https://oauth2.googleapis.com/token', { method: 'POST',
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${header}.${payload}.${base64url(signature)}` }),
    signal: AbortSignal.timeout(15000) });
  if (!result.ok) throw new Error('Firebase authentication failed');
  const body = await result.json();
  if (!body.access_token) throw new Error('Firebase authentication failed');
  return { project: account.project_id, token: body.access_token };
}

// Only fixed application copy is allowed on the lock screen.
const customerAlerts: Record<string, { en: string[]; zh: string[]; ms: string[] }> = {
  "Booking expired": {
    en: ["Booking expired", "This appointment is no longer available."],
    zh: ["预约已过期", "此预约时段已失效。"],
    ms: ["Tempahan tamat tempoh", "Janji temu ini tidak lagi tersedia."],
  },
  "Provider did not confirm in time": {
    en: ["Provider did not confirm in time", "The appointment time passed before the provider confirmed your request."],
    zh: ["服务商未及时确认", "预约时间已过，服务商未确认您的请求。"],
    ms: ["Penyedia tidak mengesahkan tempahan tepat pada masanya", "Waktu janji temu telah berlalu sebelum penyedia mengesahkan permintaan anda."],
  },
  "Provider did not start the service in time": {
    en: ["Provider did not start the service in time", "Your paid booking expired before the provider recorded a start. Open the booking for details."],
    zh: ["服务商未及时开始服务", "您的已付款预约已过期，服务商未登记开始服务。请打开预约查看详情。"],
    ms: ["Penyedia tidak memulakan perkhidmatan tepat pada masanya", "Tempahan berbayar anda tamat sebelum penyedia merekodkan permulaan kerja. Buka tempahan untuk butiran."],
  },
  "Service completion overdue": {
    en: ["Service completion overdue", "Your booking expired before completion was recorded."],
    zh: ["服务未按时完成", "预约已过期，尚无服务完成记录。"],
    ms: ["Perkhidmatan belum direkodkan selesai", "Tempahan anda tamat sebelum kerja direkodkan selesai."],
  },
  "Payment window ended": {
    en: ["Payment window ended", "The payment deadline passed without a verified payment. Choose a new appointment to book again."],
    zh: ["付款期限已过", "付款期限已过，系统未收到已验证的付款。请另选预约时段。"],
    ms: ["Tempoh pembayaran tamat", "Tempoh pembayaran tamat tanpa bayaran yang disahkan. Pilih janji temu baharu untuk menempah semula."],
  },
  "Refund confirmed": {
    en: ["Refund confirmed", "Stripe confirmed your refund. Check Help Centre for its status."],
    zh: ["退款已确认", "Stripe 已确认退款。请到帮助中心查看状态。"],
    ms: ["Bayaran balik disahkan", "Stripe mengesahkan bayaran balik anda. Semak statusnya di Pusat Bantuan."],
  },
  "Refund failed": {
    en: ["Refund failed", "Your refund could not be completed. Contact support in Help Centre."],
    zh: ["退款失败", "退款未能完成，请在帮助中心联系支持。"],
    ms: ["Bayaran balik gagal", "Bayaran balik tidak berjaya. Hubungi sokongan di Pusat Bantuan."],
  },
  "Refund cancelled": {
    en: ["Refund cancelled", "Your refund was cancelled. Contact support in Help Centre."],
    zh: ["退款已取消", "退款已取消，请在帮助中心联系支持。"],
    ms: ["Bayaran balik dibatalkan", "Bayaran balik dibatalkan. Hubungi sokongan di Pusat Bantuan."],
  },
  "Refund processing": {
    en: ["Refund processing", "Your refund is being processed. Follow its progress in Help Centre."],
    zh: ["退款处理中", "退款正在处理中，请到帮助中心查看进度。"],
    ms: ["Bayaran balik sedang diproses", "Bayaran balik sedang diproses. Semak kemajuannya di Pusat Bantuan."],
  },
  "Refund update": {
    en: ["Refund update", "Open Help Centre to check your refund."],
    zh: ["退款进度", "请打开帮助中心查看退款。"],
    ms: ["Status bayaran balik", "Buka Pusat Bantuan untuk menyemak bayaran balik anda."],
  },
  "Support response": {
    en: ["Support response", "An administrator replied to your support request. Open it to read the response."],
    zh: ["客服回复", "管理员已回复您的支持请求，请打开查看。"],
    ms: ["Jawapan sokongan", "Pentadbir telah membalas permintaan sokongan anda. Buka untuk membaca jawapan."],
  },
  "Booking declined": {
    en: ["Booking declined", "The provider declined your request. Open the booking for details."],
    zh: ["服务商已拒绝预约", "服务商已拒绝您的请求。请打开预约查看详情。"],
    ms: ["Penyedia menolak tempahan", "Penyedia menolak permintaan anda. Buka tempahan untuk butiran."],
  },
  "Booking cancelled": {
    en: ["Booking cancelled", "Open the booking to check its cancellation details."],
    zh: ["预约已取消", "请打开预约查看取消详情。"],
    ms: ["Tempahan dibatalkan", "Buka tempahan untuk menyemak butiran pembatalan."],
  },
  "Service In-Progress": {
    en: ["Service In-Progress", "The provider has started your service."],
    zh: ["服务已开始", "服务商已开始为您服务。"],
    ms: ["Perkhidmatan telah bermula", "Penyedia telah memulakan perkhidmatan anda."],
  },
  "Service Completed": {
    en: ["Service Completed", "The provider marked your service complete. Open the booking to review it."],
    zh: ["服务已完成", "服务商已标记服务完成。请打开预约查看并评价。"],
    ms: ["Perkhidmatan selesai", "Penyedia menandakan perkhidmatan selesai. Buka tempahan untuk membuat ulasan."],
  },
  "Technician dispatched": {
    en: ["Technician dispatched", "Your technician is on the way."],
    zh: ["技术人员已出发", "技术人员正在前往服务地点。"],
    ms: ["Juruteknik telah bertolak", "Juruteknik sedang dalam perjalanan."],
  },
  "Technician arrived": {
    en: ["Technician arrived", "Your technician has arrived."],
    zh: ["技术人员已到达", "技术人员已到达。"],
    ms: ["Juruteknik telah tiba", "Juruteknik anda telah tiba."],
  },
};

export function pushCopy(title: string, language: string): { title: string; body: string } {
  const name = title === 'Booking Cancelled' ? 'Booking cancelled'
    : title === 'Technician on the way' ? 'Technician dispatched' : title;
  const alert = Object.hasOwn(customerAlerts, name) && customerAlerts[name];
  if (alert) {
    const [heading, body] = alert[language === 'zh' || language === 'ms' ? language : 'en'];
    return {title: heading, body};
  }
  const accepted = title === 'Your slot was accepted';
  const zh = language === 'zh', ms = language === 'ms';
  if (title === 'Booking requested') return {
    title: zh ? '预约已提交' : ms ? 'Tempahan Dihantar' : 'Booking Requested',
    body: zh ? '我们会在服务商回复后通知您。' : ms ? 'Kami akan memaklumkan anda apabila penyedia membalas.' : 'We’ll notify you when the provider responds.',
  };
  if (title === 'Payment verified' || title === 'FPX payment verified') return {
    title: zh ? '付款成功' : ms ? 'Pembayaran Berjaya' : 'Payment Successful',
    body: zh ? '请打开 Local Life Service Assistant 查看收据和预约。' : ms ? 'Buka Local Life Service Assistant untuk resit dan tempahan anda.' : 'Open Local Life Service Assistant to view your receipt and booking.',
  };
  // Lock-screen text deliberately omits names, addresses and payment amounts.
  return {
    title: accepted ? (zh ? '预约已接受' : ms ? 'Tempahan Diterima' : 'Booking Accepted')
      : (zh ? '预约有新消息' : ms ? 'Kemas Kini Tempahan' : 'Booking Update'),
    body: accepted ? (zh ? '请打开 Local Life Service Assistant 并在付款时限前完成付款。' : ms ? 'Buka Local Life Service Assistant dan bayar sebelum tempoh pembayaran tamat.' : 'Open Local Life Service Assistant and pay before your payment window closes.')
      : (zh ? '请打开 Local Life Service Assistant 查看重要的预约或付款更新。' : ms ? 'Buka Local Life Service Assistant untuk kemas kini penting tempahan atau pembayaran.' : 'Open Local Life Service Assistant for an important booking or payment update.'),
  };
}

export async function sendPush(job: Job, access: { project: string; token: string }, deps: Dependencies): Promise<string> {
  const remaining = Math.floor((Date.parse(job.expires_at) - deps.now()) / 1000);
  if (!Number.isFinite(remaining) || remaining <= 0) return 'rejected';
  const result = await deps.fetch(`https://fcm.googleapis.com/v1/projects/${access.project}/messages:send`, {
    method: 'POST', headers: { Authorization: `Bearer ${access.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: { token: job.token,
      notification: pushCopy(job.payload.title, job.payload.language),
      data: { notification_id: job.notification_id },
      android: { priority: 'HIGH', ttl: `${Math.min(remaining, 21600)}s`,
        collapse_key: job.notification_id,
        notification: { channel_id: 'booking_alerts', icon: 'ic_stat_home_serve', color: '#FF6B00',
          tag: job.notification_id, visibility: 'PRIVATE', sound: 'default' } },
    } }), signal: AbortSignal.timeout(15000),
  });
  if (result.ok) return 'sent';
  const body = await result.json().catch(() => ({}));
  if (body.error?.details?.some((detail: any) => detail.errorCode === 'UNREGISTERED')) return 'invalid_token';
  // Credentials, quotas and temporary provider failures can be repaired and retried.
  return [400, 404].includes(result.status) ? 'rejected' : 'retry';
}

export function receiptMessage(payload: Record<string, any>) {
  if (!Number.isSafeInteger(payload.amount_sen) || payload.amount_sen <= 0 || payload.test_mode !== true) throw new Error('Invalid receipt');
  const amount = `RM ${(payload.amount_sen / 100).toFixed(2)}`;
  if (payload.receipt_type === 'refund_returned') {
    return { subject: 'Local Life Service Assistant — Refund Update (Sandbox)',
      text: `The previously confirmed sandbox refund of ${amount} could not be completed. Open Help Centre for the latest status and contact support. No real money was moved.` };
  }
  if (payload.receipt_type === 'refund') {
    return { subject: 'Local Life Service Assistant — Refund Receipt (Sandbox)',
      text: `Stripe confirmed a sandbox refund of ${amount}. No real money was moved. View the refund in Help Centre.` };
  }
  if (payload.receipt_url == null) {
    return { subject: 'Local Life Service Assistant — Payment Receipt (Sandbox)',
      text: `Your sandbox payment of ${amount} was verified. No real money was collected. Open Local Life Service Assistant to view your receipt.` };
  }
  const url = new URL(payload.receipt_url);
  if (url.protocol !== 'https:' || url.hostname !== 'pay.stripe.com' || url.username || url.password || url.port || !url.pathname.startsWith('/receipts/')) throw new Error('Invalid receipt URL');
  const escaped = url.toString().replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
  return { subject: 'Local Life Service Assistant — Payment Receipt (Sandbox)',
    text: `Local Life Service Assistant\nPayment Receipt\n${amount}\nYour sandbox payment was verified. No real money was collected.\nView your e-receipt: ${url}\nOpen Local Life Service Assistant for your booking status.`,
    html: `<div style="background:#f7f8fa;padding:32px 16px;font-family:Arial,sans-serif;color:#172033"><div style="max-width:480px;margin:auto;background:white;border:1px solid #e5e7eb;border-radius:20px;padding:28px"><p style="color:#ff6b00;font-weight:bold;letter-spacing:1px">Local Life Service Assistant</p><h1 style="font-size:24px">Payment Receipt</h1><p style="font-size:32px;font-weight:bold">${amount}</p><p>Your sandbox payment was verified. No real money was collected.</p><a href="${escaped}" style="display:inline-block;background:#ff6b00;color:#fff;text-decoration:none;padding:14px 24px;border-radius:28px;font-weight:bold">View E-Receipt</a><p style="font-size:13px;color:#64748b;margin-top:24px">Open Local Life Service Assistant for your booking status.</p></div></div>` };
}

async function originalCheckoutEmail(intent: string, deps: Dependencies): Promise<string | undefined> {
  if (!/^pi_[a-zA-Z0-9]+$/.test(intent)) return;
  const key = required(deps, 'STRIPE_SECRET_KEY');
  if (!key.startsWith('sk_test_')) throw new Error('Sandbox key required');
  const response = await deps.fetch(`https://api.stripe.com/v1/checkout/sessions?payment_intent=${intent}&limit=2`, {
    headers: { Authorization: `Bearer ${key}`, 'Stripe-Version': '2025-02-24.acacia' }, signal: AbortSignal.timeout(15000),
  });
  if (!response.ok) throw new Error('Receipt recipient lookup unavailable');
  const result = await response.json();
  const session = result.data?.[0];
  if (result.has_more !== false || result.data?.length !== 1 || session?.payment_intent !== intent ||
      session.livemode !== false || session.mode !== 'payment' || session.status !== 'complete' || session.payment_status !== 'paid') return;
  return session.customer_details?.email;
}

export async function sendReceipt(job: Job, deps: Dependencies): Promise<string> {
  // Resend's shared testing sender can deliver only to its verified account owner.
  // Never redirect a different customer's receipt to that mailbox.
  const testRecipient = deps.env('RECEIPT_TEST_RECIPIENT')?.trim().toLowerCase();
  const configuredFrom = required(deps, 'RECEIPT_FROM_EMAIL').trim();
  // Keep the verified sending mailbox; the product display name is app-owned.
  const mailbox = configuredFrom.match(/<([^<>]+)>$/)?.[1] ?? configuredFrom;
  if (!/^[^\s<>@]+@[^\s<>@]+\.[^\s<>@]+$/.test(mailbox)) throw new Error('Invalid receipt sender');
  const from = `Local Life Service Assistant <${mailbox}>`;
  if (/@resend\.dev\b/i.test(from) && !testRecipient) throw new Error('Test recipient required');
  const email = job.payload.email ?? (['refund', 'refund_returned'].includes(job.payload.receipt_type)
    ? await originalCheckoutEmail(job.payload.payment_intent, deps) : undefined);
  if (typeof email !== 'string' || email.length > 254 || !/^[^\s<>@,;]+@[^\s<>@,;]+\.[^\s<>@,;]+$/.test(email)) return 'rejected';
  if (testRecipient && email.toLowerCase() !== testRecipient) return 'rejected';
  const message = receiptMessage(job.payload);
  const response = await deps.fetch('https://api.resend.com/emails', { method: 'POST',
    headers: { Authorization: `Bearer ${required(deps, 'RESEND_API_KEY')}`, 'Content-Type': 'application/json', 'Idempotency-Key': `home-serve-receipt-${job.id}` },
    body: JSON.stringify({ from, to: [email], ...message }),
    signal: AbortSignal.timeout(15000) });
  return response.ok ? 'sent' : [400, 422].includes(response.status) ? 'rejected' : 'retry';
}

export async function handleDelivery(request: Request, deps: Dependencies): Promise<Response> {
  if (request.method !== 'POST') return json({ error: 'Use POST' }, 405);
  const secret = deps.env('DELIVERY_WORKER_SECRET');
  const provided = request.headers.get('Authorization')?.replace(/^Bearer /, '') ?? '';
  if (!secret || secret.length < 32 || provided.length !== secret.length) return json({ error: 'Unauthorized' }, 401);
  let diff = 0; for (let i = 0; i < secret.length; i++) diff |= secret.charCodeAt(i) ^ provided.charCodeAt(i);
  if (diff !== 0) return json({ error: 'Unauthorized' }, 401);
  const started = deps.now();
  const counts = { sent: 0, deferred: 0 };
  const failures: string[] = [];
  for (const kind of ['push', 'email']) {
    if (deps.env(kind === 'push' ? 'DELIVERY_PUSH_ENABLED' : 'DELIVERY_EMAIL_ENABLED') !== 'true') continue;
    try {
      // Validate provider configuration before leasing jobs so outages don't consume retries.
      const access = kind === 'push' ? await fcmAccess(deps) : null;
      if (kind === 'email') { required(deps, 'RESEND_API_KEY'); required(deps, 'RECEIPT_FROM_EMAIL'); }
      const jobs: Job[] = await rpc(deps, 'claim_deliveries', { p_kind: kind });
      for (const job of jobs) {
        if (deps.now() - started > 90000) break; // Unprocessed leases become eligible again.
        let result: string;
        try { result = kind === 'push' ? await sendPush(job, access!, deps) : await sendReceipt(job, deps); }
        catch (_) { result = 'retry'; }
        await rpc(deps, 'finish_delivery', { p_id: job.id, p_lease: job.lease_id, p_result: result });
        if (result === 'sent') counts.sent++; else counts.deferred++;
      }
    } catch (_) { failures.push(kind); }
  }
  // Never log tokens, email addresses, private keys, provider response bodies or receipts.
  return json({ ...counts, unavailable: failures }, failures.length ? 503 : 200);
}
