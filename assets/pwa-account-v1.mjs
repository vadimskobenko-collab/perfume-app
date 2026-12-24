// Staging-only transport. Not loaded by the current storefront.
export function normalizePhone(value) {
  const raw = String(value).trim();
  if (!/^[+\d\s()-]+$/.test(raw)) throw new Error('Введите номер телефона');
  let digits = raw.replace(/\D/g, '');
  if (digits.length === 11 && digits.startsWith('8')) digits = '7' + digits.slice(1);
  if (!/^7\d{10}$/.test(digits)) throw new Error('Введите номер в формате +7');
  return '+' + digits;
}
export function createPwaAccount({shop, auth, request, config}) {
  if (!['gagarin','minina'].includes(shop)) throw new Error('Unknown shop');
  const enabled = () => {
    if (config?.shop !== shop || config?.pwaAccountV1 !== true) throw new Error('Вход по телефону пока недоступен');
  };
  let pendingPhone = null;
  async function sendCode(value, captchaToken) {
    enabled();
    const phone = normalizePhone(value);
    if (!captchaToken) throw new Error('Подтвердите, что вы не робот');
    pendingPhone = null;
    const {error} = await auth.signInWithOtp({phone,options:{captchaToken}});
    if (error) throw new Error('Не удалось отправить код. Повторите позже.');
    pendingPhone = phone;
  }
  async function verifyCode(code) {
    enabled();
    if (!pendingPhone || !/^\d{6}$/.test(String(code))) throw new Error('Введите шестизначный код');
    const {data,error} = await auth.verifyOtp({phone:pendingPhone,token:String(code),type:'sms'});
    if (error || !data?.session?.access_token) throw new Error('Не удалось подтвердить код');
    pendingPhone = null;
    return call('pwa_identity_v1');
  }
  async function call(action, payload={}) {
    enabled();
    if (!['pwa_identity_v1','pwa_history_v1','pwa_order_v1','pwa_cancel_v1','pwa_profile_v1'].includes(action)) throw new Error('Unknown action');
    if (action === 'pwa_order_v1' && config.pwaCheckoutV1 !== true) throw new Error('Оформление без Telegram пока недоступно');
    const {data,error} = await auth.getSession();
    const token = data?.session?.access_token;
    if (error || !token) throw new Error('Войдите в личный кабинет');
    // Backend must verify access token, derive identity, authorize shop and validate all payload.
    return request({body:{...payload,shop,action},headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'}});
  }
  async function signOut() {
    pendingPhone = null;
    const {error} = await auth.signOut({scope:'local'});
    if (error) throw new Error('Не удалось завершить сеанс');
  }
  return {sendCode,verifyCode,call,signOut};
}
