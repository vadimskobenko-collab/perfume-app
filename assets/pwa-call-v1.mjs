// Staging only. Not imported by index.html. Backend must enforce all security rules.
export function normalizePhone(value) {
  if(typeof value !== 'string' || !/^[+\d ()-]+$/.test(value.trim())) throw Error('Введите номер телефона');
  let digits=value.replace(/\D/g,'');
  if(digits.length===11 && digits[0]==='8') digits='7'+digits.slice(1);
  if(!/^7\d{10}$/.test(digits)) throw Error('Введите номер +7 и 10 цифр');
  return '+'+digits;
}
const opaque=v=>typeof v==='string' && /^[A-Za-z0-9._~-]{32,512}$/.test(v);
const dial=v=>typeof v==='string' && /^\+[1-9]\d{6,14}$/.test(v);
export function createCallLogin({shop,config,request,now=()=>Date.now()}) {
  if(!['gagarin','minina'].includes(shop)||typeof request!=='function') throw Error('Invalid shop');
  let state={status:'idle'}, challenge=null, session=null, nextPoll=0, generation=0, busy=false;
  const enabled=()=>config?.shop===shop && config?.pwaCallV1===true;
  const view=()=>({...state,busy});
  function clear(status='idle'){generation++;challenge=null;session=null;nextPoll=0;busy=false;state={status};return view()}
  function requireEnabled(){if(!enabled())throw Error('Вход по звонку пока недоступен')}
  async function start(phone){
    requireEnabled();
    if(busy||state.status==='pending'||state.status==='verified')throw Error('Сначала завершите текущую проверку');
    const normalized=normalizePhone(phone), g=++generation;
    busy=true;challenge=null;session=null;state={status:'starting'};
    try{
      const data=await request({shop,action:'pwa_call_start_v1',phone:normalized});
      if(g!==generation)return view();
      if(data?.shop!==shop||data.status!=='pending'||!opaque(data.challenge)||!dial(data.dial)||
         (data.backup_dial!=null&&!dial(data.backup_dial))||
         !Number.isInteger(data.expires_in)||data.expires_in<1||data.expires_in>300)throw Error('bad response');
      challenge=data.challenge;nextPoll=now()+3000;
      state={status:'pending',phone:normalized,dial:data.dial,backupDial:data.backup_dial||null,expiresAt:now()+data.expires_in*1000};
    }catch{if(g===generation){challenge=null;state={status:'error',message:'Не удалось начать проверку. Попробуйте позже.'}}}
    finally{if(g===generation)busy=false}
    return view();
  }
  async function poll(){
    requireEnabled();
    if(state.status!=='pending'||!challenge||busy)return view();
    if(now()>=state.expiresAt)return clear('expired');
    if(now()<nextPoll)return view();
    const g=generation;busy=true;nextPoll=now()+3000;
    try{
      const data=await request({shop,action:'pwa_call_status_v1',challenge});
      if(g!==generation)return view();
      if(now()>=state.expiresAt)return clear('expired');
      if(data?.shop!==shop)throw Error('wrong shop');
      if(data.status==='verified'){
        if(!opaque(data.session_token))throw Error('missing session');
        session=data.session_token;challenge=null;state={status:'verified'};
      }else if(data.status==='expired'){return clear('expired')}
      else if(data.status!=='pending')throw Error('invalid status');
    }catch{if(g===generation){state={...state,message:'Не удалось проверить звонок. Проверка может быть повторена.'}}}
    finally{if(g===generation)busy=false}
    return view();
  }
  // Session is kept in memory only. Do not copy it to URLs, logs or localStorage.
  // Staging server must validate this opaque token on every account/checkout request.
  function getSession(){return state.status==='verified'?session:null}
  function reset(){return clear()}
  return {start,poll,reset,getState:view,getSession};
}
