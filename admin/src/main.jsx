import React,{useEffect,useMemo,useState,useCallback} from 'react';
import{createRoot}from'react-dom/client';
import{createClient}from'@supabase/supabase-js';
import'./style.css';
import NotifyPanel from'./NotifyPanel.jsx';
import TopupPanel from'./TopupPanel.jsx';

const url=import.meta.env.VITE_SUPABASE_URL,key=import.meta.env.VITE_SUPABASE_ANON_KEY;
const db=url&&key?createClient(url,key):null;

const TABS=[['home','الرئيسية'],['ads','الإعلانات'],['reports','البلاغات'],['users','المستخدمون'],['topup','شحن النقاط'],['support','الدعم'],['donations','التبرعات'],['notify','الإشعارات'],['banners','البانرات']];
const POINT_IQD=100; // قيمة النقطة بالدينار (نفس kPointValueIQD بالتطبيق)
const ST={pending:'قيد المراجعة',active:'منشور',rejected:'مرفوض',hidden:'مخفي',removed:'محذوف',sold:'مباع',draft:'مسودة',
 open:'جديد',reviewing:'قيد المعالجة',resolved:'تمت المعالجة',dismissed:'مهمل',suspended:'موقوف',deleted:'محذوف'};
const AD_FILTERS=[['pending','قيد المراجعة'],['active','منشورة'],['hidden','مخفية'],['rejected','مرفوضة'],['removed','محذوفة'],['all','الكل']];
const REP_FILTERS=[['open','جديدة'],['reviewing','قيد المعالجة'],['done','منتهية'],['all','الكل']];
const USER_FILTERS=[['all','الكل'],['active','نشطون'],['suspended','موقوفون']];
const DEFAULT_FILTER={ads:'pending',reports:'open',users:'all'};
const norm=s=>String(s||'').replace(/\D/g,'').replace(/^964/,'').replace(/^0/,'');
const fmt=d=>d?new Date(d).toLocaleString('ar-IQ',{dateStyle:'medium',timeStyle:'short'}):'';
const who=p=>p?(p.display_name||p.phone||String(p.id).slice(0,8)):'—';
function matches(q,texts,phones){
 q=q.trim().toLowerCase();if(!q)return true;
 if(texts.some(t=>String(t||'').toLowerCase().includes(q)))return true;
 const d=norm(q);return d.length>=3&&phones.some(p=>norm(p).includes(d));
}
async function profilesMap(ids){
 const u=[...new Set(ids.filter(Boolean))],m={};
 for(let i=0;i<u.length;i+=100){
  const{data}=await db.from('profiles').select('id,display_name,phone,account_status').in('id',u.slice(i,i+100));
  (data||[]).forEach(p=>{m[p.id]=p});
 }
 return m;
}

function SupportImg({path}){
 const[url,setUrl]=useState(null),[err,setErr]=useState('');
 useEffect(()=>{let ok=true;
  db.storage.from('support-images').createSignedUrl(path,3600).then(({data,error})=>{if(!ok)return;if(error)setErr(error.message);else setUrl(data.signedUrl)});
  return()=>{ok=false}},[path]);
 if(err)return <div className="note">تعذر تحميل الصورة: {err}</div>;
 if(!url)return <div className="muted">جاري تحميل الصورة...</div>;
 return <a href={url} target="_blank" rel="noreferrer"><img src={url} alt="صورة المشكلة" style={{maxWidth:'100%',maxHeight:320,borderRadius:10,marginTop:8,display:'block'}}/></a>
}

function Badge({s}){return <span className={'badge b-'+s}>{ST[s]||s}</span>}

function Modal({m,close}){
 const[val,setVal]=useState(m.initial||'');const[busy,setBusy]=useState(false);
 async function ok(){
  if(m.required&&!val.trim())return;
  setBusy(true);try{await m.onConfirm(val.trim())}finally{setBusy(false);close()}
 }
 return <div className="overlay" onClick={close}><div className="modal" onClick={e=>e.stopPropagation()}>
  <h3>{m.title}</h3>{m.text&&<p>{m.text}</p>}
  {m.field&&<textarea autoFocus value={val} onChange={e=>setVal(e.target.value)} placeholder={m.field}/>}
  <div className="row"><button className="ghost" onClick={close}>إلغاء</button>
  <button className={m.danger?'danger':''} disabled={busy||(m.required&&!val.trim())} onClick={ok}>{busy?'...':m.confirm||'تأكيد'}</button></div>
 </div></div>
}

const ADMIN_EMAIL='admin@souqna.example';

function Login({setSession}){
 const[pass,setPass]=useState(''),[show,setShow]=useState(false),[busy,setBusy]=useState(false),[msg,setMsg]=useState('');
 async function go(){
  setMsg('');
  if(!pass){setMsg('اكتب كلمة السر');return}
  setBusy(true);
  try{
   const{data,error}=await db.auth.signInWithPassword({email:ADMIN_EMAIL,password:pass});
   if(error)throw error;
   setSession(data.session);
  }catch(e){
   setMsg(/invalid login/i.test(e.message)?'كلمة السر غير صحيحة':e.message);
  }
  setBusy(false);
 }
 const onKey=e=>{if(e.key==='Enter')go()};
 return <main className="login"><h1>سوقنا — الإدارة</h1>
  <input dir="ltr" type={show?'text':'password'} autoComplete="current-password" value={pass} onChange={e=>setPass(e.target.value)} onKeyDown={onKey} placeholder="كلمة السر"/>
  <label style={{display:'block',margin:'10px 0',fontSize:13,color:'#667'}}><input type="checkbox" style={{display:'inline',width:'auto',margin:'0 0 0 6px',padding:0}} checked={show} onChange={e=>setShow(e.target.checked)}/> إظهار كلمة السر</label>
  <button disabled={busy} onClick={go}>{busy?'...':'دخول'}</button><p>{msg}</p></main>
}

function App(){
 const[session,setSession]=useState(null),[ready,setReady]=useState(false),[role,setRole]=useState(undefined);
 const[tab,setTab]=useState('home'),[filter,setFilter]=useState(''),[q,setQ]=useState('');
 const[rows,setRows]=useState([]),[extra,setExtra]=useState({}),[loading,setLoading]=useState(false);
 const[toast,setToast]=useState(null),[modal,setModal]=useState(null),[stats,setStats]=useState(null);
 const[openId,setOpenId]=useState(null),[reply,setReply]=useState(''),[pid,setPid]=useState(''),[ppts,setPpts]=useState('');

 const say=(text,bad)=>{setToast({text,bad});setTimeout(()=>setToast(null),3500)};
 const go=(t,f,s)=>{setTab(t);setFilter(f??DEFAULT_FILTER[t]??'');setQ(s||'');setOpenId(null)};

 useEffect(()=>{if(!db){setReady(true);return}
  db.auth.getSession().then(({data})=>{setSession(data.session);setReady(true)});
  const{data:{subscription}}=db.auth.onAuthStateChange((_e,s)=>setSession(s));return()=>subscription.unsubscribe()},[]);
 useEffect(()=>{if(!session){setRole(undefined);return}
  db.from('admin_users').select('role').eq('user_id',session.user.id).maybeSingle().then(({data})=>setRole(data?data.role:null))},[session]);

 const loadStats=useCallback(async()=>{
  const c=async(t,f)=>{let x=db.from(t).select('id',{count:'exact',head:true});x=f(x);const{count}=await x;return count||0};
  const[a,r,u,s]=await Promise.all([
   c('ads',x=>x.eq('status','pending')),c('reports',x=>x.in('status',['open','reviewing'])),
   c('profiles',x=>x.eq('account_status','suspended')),
   db.from('support_messages').select('user_id,ticket_id,from_admin,sent_at').order('sent_at',{ascending:false}).limit(500).then(({data})=>{
    const seen={};let n=0;(data||[]).forEach(m=>{const k=m.ticket_id||m.user_id;if(seen[k])return;seen[k]=1;if(!m.from_admin)n++});return n})]);
  setStats({ads:a,reports:r,users:u,support:s});
 },[]);

 const load=useCallback(async()=>{
  if(!db||!session)return;setLoading(true);
  try{
   if(tab==='home'){await loadStats();setRows([])}
   else if(tab==='ads'){
    const{data,error}=await db.from('ads').select('id,title,description,price,currency,status,seller_id,created_at,moderation_reason').order('created_at',{ascending:false}).limit(300);
    if(error)throw error;
    const pm=await profilesMap(data.map(a=>a.seller_id));
    const{data:rp}=await db.from('reports').select('ad_id').in('status',['open','reviewing']).not('ad_id','is',null);
    const rc={};(rp||[]).forEach(x=>{rc[x.ad_id]=(rc[x.ad_id]||0)+1});
    setExtra({pm,rc});setRows(data);
   }else if(tab==='reports'){
    const{data,error}=await db.from('reports').select('*').order('created_at',{ascending:false}).limit(300);
    if(error)throw error;
    const adIds=[...new Set(data.map(r=>r.ad_id).filter(Boolean))];
    const ads={};
    for(let i=0;i<adIds.length;i+=100){const{data:d}=await db.from('ads').select('id,title,status,seller_id').in('id',adIds.slice(i,i+100));(d||[]).forEach(a=>{ads[a.id]=a})}
    const target=r=>r.reported_user_id||(ads[r.ad_id]&&ads[r.ad_id].seller_id);
    const pm=await profilesMap(data.flatMap(r=>[r.reporter_id,target(r)]));
    const cnt={};data.forEach(r=>{const t=target(r);if(t)cnt[t]=(cnt[t]||0)+1});
    setExtra({ads,pm,cnt,target});setRows(data);
   }else if(tab==='users'){
    const{data,error}=await db.from('profiles').select('id,public_id,display_name,phone,account_status,suspended_reason,created_at,merchant_tier,merchant_until').order('created_at',{ascending:false}).limit(1000);
    if(error)throw error;
    const{data:pts}=await db.from('user_points').select('user_id,balance');const bal={};(pts||[]).forEach(p=>{bal[p.user_id]=p.balance});
    const{data:rp}=await db.from('reports').select('ad_id,reported_user_id');
    const aid=[...new Set((rp||[]).map(r=>r.ad_id).filter(Boolean))],sel={};
    for(let i=0;i<aid.length;i+=100){const{data:d}=await db.from('ads').select('id,seller_id').in('id',aid.slice(i,i+100));(d||[]).forEach(a=>{sel[a.id]=a.seller_id})}
    const cnt={};(rp||[]).forEach(r=>{const t=r.reported_user_id||sel[r.ad_id];if(t)cnt[t]=(cnt[t]||0)+1});
    const{data:adm}=await db.from('admin_users').select('user_id');
    setExtra({bal,cnt,adm:new Set((adm||[]).map(a=>a.user_id))});setRows(data);
   }else if(tab==='support'){
    const{data,error}=await db.from('support_messages').select('*').order('sent_at',{ascending:false}).limit(1000);
    if(error)throw error;
    const{data:tk}=await db.from('support_tickets').select('id,subject,status').limit(1000);
    const tm={};(tk||[]).forEach(t=>{tm[t.id]=t});
    const pm=await profilesMap(data.map(m=>m.user_id));const map={};
    data.forEach(m=>{const k=m.ticket_id||('u'+m.user_id);const t=map[k]||(map[k]={id:k,ticket_id:m.ticket_id,user_id:m.user_id,name:who(pm[m.user_id])||String(m.user_id).slice(0,8),phone:(pm[m.user_id]||{}).phone,subject:(tm[m.ticket_id]||{}).subject,status:(tm[m.ticket_id]||{}).status||'open',messages:[],last:m.sent_at});t.messages.unshift(m)});
    const list=Object.values(map).map(t=>({...t,needsReply:t.status!=='closed'&&!t.messages[t.messages.length-1].from_admin}));
    list.sort((a,b)=>b.last.localeCompare(a.last));setRows(list);
   }else if(tab==='donations'){
    const{data,error}=await db.rpc('admin_donations');
    if(error)throw error;
    setRows(data||[]);
   }else if(tab==='banners'){
    const{data,error}=await db.from('home_banners').select('*').order('sort_order',{ascending:true});
    if(error)throw error;
    setRows(data||[]);
   }else setRows([]);
  }catch(e){say(e.message,true)}
  setLoading(false);
 },[tab,session,loadStats]);
 useEffect(()=>{load()},[load]);

 // ---- الإجراءات: كلها عبر دوال آمنة وتظهر النتيجة فوراً ----
 async function rpc(name,args,okMsg,after){
  const{data,error}=await db.rpc(name,args);
  if(error){say(error.message,true);return false}
  say(okMsg);if(after)after(data);return true;
 }
 const askModal=m=>setModal(m);
 function moderate(ad,status){
  const labels={active:'قبول الإعلان',rejected:'رفض الإعلان',hidden:'إخفاء الإعلان',removed:'حذف الإعلان',pending:'إعادة للمراجعة'};
  const done={active:'تم قبول الإعلان ونشره',rejected:'تم رفض الإعلان',hidden:'تم إخفاء الإعلان',removed:'تم حذف الإعلان',pending:'أُعيد الإعلان للمراجعة'};
  const run=reason=>rpc('admin_moderate_ad',{p_ad:ad.id,p_status:status,p_reason:reason||null},done[status],()=>{
   setRows(rs=>rs.map(r=>r.id===ad.id?{...r,status,moderation_reason:reason||null}:r));loadStats()});
  if(status==='rejected'||status==='hidden'||status==='removed')
   askModal({title:labels[status],text:ad.title,field:'السبب (يصل لصاحب الإعلان)',required:status==='rejected',danger:true,confirm:labels[status],onConfirm:run});
  else run('');
 }
 function handleReport(r,action,label,opts={}){
  const run=note=>rpc('admin_handle_report',{p_report:r.id,p_action:action,p_note:note||null},'تم: '+label,()=>load());
  if(opts.noModal)run('');
  else askModal({title:label,text:opts.text,field:opts.field||'ملاحظة (اختياري)',required:!!opts.required,danger:!!opts.danger,confirm:label,onConfirm:run});
 }
 function setUserStatus(u,status){
  const run=reason=>rpc('admin_set_user_status',{p_user:u.id,p_status:status,p_reason:reason||null},status==='suspended'?'تم إيقاف الحساب وإخفاء إعلاناته':'تم تفعيل الحساب',()=>load());
  if(status==='suspended')askModal({title:'إيقاف الحساب',text:who(u)+' — سيتم إخفاء كل إعلاناته',field:'سبب الإيقاف',required:true,danger:true,confirm:'إيقاف',onConfirm:run});
  else run('');
 }
 function addPointsById(){
  const id=Number(String(pid).replace(/\D/g,'')),n=Number(String(ppts).replace(/\D/g,''));
  if(!id||!n){say('اكتب رقم الـ ID وعدد النقاط',true);return}
  if(!confirm('إضافة '+n+' نقطة للمستخدم رقم '+id+'؟'))return;
  rpc('admin_add_points_by_id',{p_public_id:id,p_points:n},'تمت إضافة النقاط',()=>{setPid('');setPpts('');load()});
 }
 function warn(userId,name){
  askModal({title:'تحذير '+name,field:'نص التحذير',required:true,confirm:'إرسال التحذير',onConfirm:m=>rpc('admin_warn_user',{p_user:userId,p_message:m},'تم إرسال التحذير')});
 }
 function addPoints(u){
  askModal({title:'نقاط '+who(u),text:'اكتب عدد النقاط (رقم سالب للخصم)',field:'مثال: 50',required:true,confirm:'تنفيذ',initial:'50',
   onConfirm:v=>{const n=Number(v);if(!n){say('رقم غير صالح',true);return}return rpc('admin_add_points',{p_user:u.id,p_amount:n},'تم تحديث النقاط',()=>load())}});
 }
 function setTier(u){
  askModal({title:'مميزات التاجر: '+who(u),text:'اكتب المستوى ثم عدد الأيام. أمثلة: 1 30 (تاجر شهر) ، 2 180 (VIP ستة أشهر) ، 0 لإلغاء المميزات. بدون أيام = بدون انتهاء',field:'مثال: 2 180',required:true,confirm:'حفظ',initial:'1 30',
   onConfirm:v=>{const[a,b]=v.trim().split(/\s+/);const t=Number(a),d=b?Number(b):null;
    if(![0,1,2].includes(t)||(d!==null&&!(d>0))){say('اكتب مثلاً: 2 180',true);return}
    return rpc('admin_set_merchant_tier',{p_user:u.id,p_tier:t,p_days:d},'تم تحديث مميزات التاجر',()=>load())}});
 }
 async function uploadBanner(e){
  const f=e.target.files&&e.target.files[0];e.target.value='';
  if(!f)return;
  if(f.size>5*1024*1024){say('حجم الصورة أكبر من 5MB',true);return}
  const ext=(f.name.split('.').pop()||'jpg').toLowerCase().replace(/[^a-z0-9]/g,'')||'jpg';
  const path=Date.now()+'.'+ext;
  setLoading(true);
  const{error:ue}=await db.storage.from('banners').upload(path,f,{contentType:f.type||'image/jpeg'});
  if(ue){setLoading(false);say(ue.message,true);return}
  const{data:pu}=db.storage.from('banners').getPublicUrl(path);
  const next=rows.reduce((m,r)=>Math.max(m,r.sort_order||0),0)+1;
  const{error}=await db.from('home_banners').insert({image_url:pu.publicUrl,sort_order:next,is_active:true});
  setLoading(false);
  if(error){say(error.message,true);return}
  say('تمت إضافة الصورة');load();
 }
 async function toggleBanner(b){
  const{error}=await db.from('home_banners').update({is_active:!b.is_active}).eq('id',b.id);
  if(error){say(error.message,true);return}load();
 }
 async function moveBanner(b,dir){
  const i=rows.findIndex(r=>r.id===b.id),o=rows[i+dir];if(!o)return;
  const a=await db.from('home_banners').update({sort_order:o.sort_order}).eq('id',b.id);
  const c=await db.from('home_banners').update({sort_order:b.sort_order}).eq('id',o.id);
  if(a.error||c.error){say((a.error||c.error).message,true);return}load();
 }
 function deleteBanner(b){
  askModal({title:'حذف الصورة',text:'ستختفي من السلايدر بالتطبيق',danger:true,confirm:'حذف',onConfirm:async()=>{
   const{error}=await db.from('home_banners').delete().eq('id',b.id);
   if(error){say(error.message,true);return}
   const p=String(b.image_url).split('/banners/')[1];
   if(p)await db.storage.from('banners').remove([decodeURIComponent(p)]);
   say('تم الحذف');load();
  }});
 }
 async function sendReply(t){
  const body=reply.trim();if(!body)return;
  const{error}=await db.from('support_messages').insert({ticket_id:t.ticket_id||null,user_id:t.user_id,sender_id:session.user.id,from_admin:true,body});
  if(error){say(error.message,true);return}setReply('');say('تم إرسال الرد');load();
 }
 async function closeTicket(t,status){
  if(!t.ticket_id)return;
  const{error}=await db.from('support_tickets').update({status}).eq('id',t.ticket_id);
  if(error){say(error.message,true);return}say(status==='closed'?'تم إغلاق التذكرة':'أُعيد فتح التذكرة');load();
 }

 const view=useMemo(()=>{
  if(tab==='ads'){
   const pm=extra.pm||{};
   const f=rows.filter(a=>(filter==='all'||a.status===filter)&&matches(q,[a.title,a.id,a.description,(pm[a.seller_id]||{}).display_name],[(pm[a.seller_id]||{}).phone]));
   return{list:f,counts:rows.reduce((c,a)=>(c[a.status]=(c[a.status]||0)+1,c),{all:rows.length})};
  }
  if(tab==='reports'){
   const pm=extra.pm||{},ads=extra.ads||{},tg=extra.target||(()=>null);
   const grp=r=>r.status==='resolved'||r.status==='dismissed'?'done':r.status;
   const f=rows.filter(r=>(filter==='all'||grp(r)===filter)&&matches(q,[r.reason,r.details,r.id,(ads[r.ad_id]||{}).title,who(pm[tg(r)]),who(pm[r.reporter_id])],[(pm[tg(r)]||{}).phone,(pm[r.reporter_id]||{}).phone]));
   return{list:f,counts:rows.reduce((c,r)=>(c[grp(r)]=(c[grp(r)]||0)+1,c),{all:rows.length})};
  }
  if(tab==='users'){
   const f=rows.filter(u=>(filter==='all'||u.account_status===filter)&&matches(q,[u.display_name,u.id,u.public_id],[u.phone]));
   return{list:f,counts:rows.reduce((c,u)=>(c[u.account_status]=(c[u.account_status]||0)+1,c),{all:rows.length})};
  }
  if(tab==='banners')return{list:rows,counts:{}};
  if(tab==='donations')return{list:rows.filter(d=>matches(q,[d.display_name],[d.phone])),counts:{}};
  if(tab==='support')return{list:rows.filter(t=>matches(q,[t.name],[t.phone])),counts:{}};
  return{list:[],counts:{}};
 },[tab,rows,extra,filter,q]);

 if(!db)return <main className="login"><h1>لوحة سوقنا</h1><p>أضف VITE_SUPABASE_URL و VITE_SUPABASE_ANON_KEY في إعدادات البيئة.</p></main>;
 if(!ready)return <main className="login"><p>جاري التحميل...</p></main>;
 if(!session)return <Login setSession={setSession}/>;
 if(role===undefined)return <main className="login"><p>جاري التحقق من الصلاحيات...</p></main>;
 if(role===null)return <main className="login"><h1>لا توجد صلاحية إدارة</h1>
  <p>هذا الحساب غير مسجل كمدير، ولهذا لا تنفذ أي أزرار. شغّل هذا الأمر في Supabase ← SQL Editor ثم أعد تسجيل الدخول:</p>
  <pre dir="ltr">{`insert into public.admin_users(user_id,role)\nvalues('${session.user.id}','super_admin');`}</pre>
  <button onClick={()=>db.auth.signOut()}>خروج</button></main>;

 const filters=tab==='ads'?AD_FILTERS:tab==='reports'?REP_FILTERS:tab==='users'?USER_FILTERS:null;
 const thread=tab==='support'?rows.find(r=>r.id===openId):null;
 const A=extra.pm||{};

 return <main>
  <header className="top"><h1>لوحة إدارة سوقنا</h1><button className="ghost" onClick={()=>db.auth.signOut()}>خروج</button></header>
  <nav className="tabs">{TABS.map(([v,l])=><button key={v} className={tab===v?'active':''} onClick={()=>go(v)}>{l}
   {stats&&((v==='ads'&&stats.ads>0&&<i>{stats.ads}</i>)||(v==='reports'&&stats.reports>0&&<i>{stats.reports}</i>)||(v==='support'&&stats.support>0&&<i>{stats.support}</i>))}</button>)}</nav>

  {tab==='home'&&<section className="grid">
   {[['ads','إعلانات بانتظار المراجعة',stats&&stats.ads,'pending'],['reports','بلاغات مفتوحة',stats&&stats.reports,'open'],['users','حسابات موقوفة',stats&&stats.users,'suspended'],['support','رسائل دعم بانتظار الرد',stats&&stats.support,'']].map(([t,l,n,f])=>
    <button key={t} className="stat" onClick={()=>go(t,f)}><b>{n==null?'…':n}</b><span>{l}</span></button>)}
  </section>}

  {filters&&<div className="tools">
   <input className="search" value={q} onChange={e=>setQ(e.target.value)} placeholder={tab==='users'?'ابحث بالاسم أو الرقم أو الـ ID':tab==='reports'?'ابحث بالسبب أو الاسم أو الرقم أو عنوان الإعلان':'ابحث بالعنوان أو اسم/رقم البائع'}/>
   <div className="chips">{filters.map(([v,l])=><button key={v} className={'chip'+(filter===v?' on':'')} onClick={()=>setFilter(v)}>{l}<i>{view.counts[v]||0}</i></button>)}</div>
  </div>}
  {(tab==='support'||tab==='donations')&&<div className="tools"><input className="search" value={q} onChange={e=>setQ(e.target.value)} placeholder="ابحث بالاسم أو الرقم"/></div>}
  {loading&&<p className="muted">جاري التحميل...</p>}
  {!loading&&tab!=='home'&&tab!=='notify'&&tab!=='topup'&&!(tab==='support'&&thread)&&view.list.length===0&&<p className="empty">لا توجد نتائج</p>}

  {tab==='banners'&&<section>
   <article className="card"><b>صور السلايدر بالصفحة الرئيسية</b>
    <p className="muted">الحجم المناسب: 1200×500 تقريباً (عرضية)، وأقل من 5MB. تتبدّل تلقائياً كل 4 ثواني.</p>
    <label className="uploadBtn" style={{display:'inline-block',background:'#087e72',color:'#fff',borderRadius:10,padding:'10px 15px',cursor:'pointer'}}>+ إضافة صورة
     <input type="file" accept="image/*" onChange={uploadBanner} style={{display:'none'}}/></label></article>
   {view.list.map((b,i)=><article key={b.id} className="card">
    <img src={b.image_url} alt="" style={{width:'100%',maxHeight:180,objectFit:'cover',borderRadius:10,opacity:b.is_active?1:.45}}/>
    <div className="actions">
     <button className="ghost" disabled={i===0} onClick={()=>moveBanner(b,-1)}>▲ فوق</button>
     <button className="ghost" disabled={i===view.list.length-1} onClick={()=>moveBanner(b,1)}>▼ تحت</button>
     <button className="ghost" onClick={()=>toggleBanner(b)}>{b.is_active?'إخفاء':'إظهار'}</button>
     <button className="danger" onClick={()=>deleteBanner(b)}>حذف</button>
    </div></article>)}
  </section>}

  {tab==='donations'&&(()=>{
   const tp=view.list.reduce((n,d)=>n+(Number(d.points)||0),0),donors=new Set(view.list.map(d=>d.user_id)).size;
   return <section>
    <section className="grid">
     <div className="stat"><b>{view.list.length}</b><span>عدد التبرعات</span></div>
     <div className="stat"><b>{tp.toLocaleString('en')}</b><span>مجموع النقاط</span></div>
     <div className="stat"><b>{(tp*POINT_IQD).toLocaleString('en')}</b><span>بالدينار العراقي</span></div>
     <div className="stat"><b>{donors}</b><span>عدد المتبرعين</span></div>
    </section>
    {view.list.map((d,i)=><article key={d.donation_id||i} className="card">
     <div className="line"><b>{d.display_name||'—'}</b><span className="tag">{Number(d.points).toLocaleString('en')} نقطة</span></div>
     <div className="meta">{d.phone&&<span dir="ltr">{d.phone}</span>}<span>{(Number(d.points)*POINT_IQD).toLocaleString('en')} دينار</span>{d.created_at&&<span>{fmt(d.created_at)}</span>}</div>
    </article>)}
   </section>})()}

  {tab==='topup'&&<TopupPanel db={db} say={say}/>}
  {tab==='notify'&&<NotifyPanel db={db} setMsg={t=>t&&say(t)}/>}

  {tab==='ads'&&<section>{view.list.map(a=>{const s=A[a.seller_id];return <article key={a.id} className="card">
   <div className="line"><b>{a.title}</b><Badge s={a.status}/></div>
   <div className="meta">{a.price!=null&&<span>{Number(a.price).toLocaleString('en')} {a.currency}</span>}<span>{fmt(a.created_at)}</span>
    {extra.rc&&extra.rc[a.id]>0&&<span className="warnTag">⚠ {extra.rc[a.id]} بلاغ</span>}</div>
   <p className="desc">{a.description}</p>
   <div className="meta"><span>البائع: {who(s)}</span>{s&&s.phone&&<span dir="ltr">{s.phone}</span>}{s&&s.account_status!=='active'&&<Badge s={s.account_status}/>}</div>
   {a.moderation_reason&&a.status!=='active'&&<div className="note">السبب: {a.moderation_reason}</div>}
   <div className="actions">
    {a.status==='pending'&&<><button onClick={()=>moderate(a,'active')}>قبول</button><button className="danger" onClick={()=>moderate(a,'rejected')}>رفض</button></>}
    {a.status==='active'&&<><button className="ghost" onClick={()=>moderate(a,'hidden')}>إخفاء</button><button className="danger" onClick={()=>moderate(a,'removed')}>حذف</button></>}
    {['hidden','rejected','removed'].includes(a.status)&&<button onClick={()=>moderate(a,'active')}>إعادة نشر</button>}
    {s&&<button className="ghost" onClick={()=>go('users','all',s.phone||s.display_name||a.seller_id)}>حساب البائع</button>}
   </div></article>})}</section>}

  {tab==='reports'&&<section>{view.list.map(r=>{
   const ad=(extra.ads||{})[r.ad_id],tid=(extra.target||(()=>null))(r),tu=(extra.pm||{})[tid],rp=(extra.pm||{})[r.reporter_id],n=(extra.cnt||{})[tid]||0,fin=r.status==='resolved'||r.status==='dismissed';
   return <article key={r.id} className="card">
   <div className="line"><b>{r.reason}</b><Badge s={r.status}/></div>
   {r.details&&<p className="desc">{r.details}</p>}
   <div className="meta"><span>{fmt(r.created_at)}</span><span>المُبلِّغ: {who(rp)}</span></div>
   {ad&&<div className="box"><small>الإعلان المُبلَّغ عنه</small><b>{ad.title}</b> <Badge s={ad.status}/></div>}
   {tu&&<div className="box"><small>المستخدم المُبلَّغ عنه</small><b>{who(tu)}</b> {tu.phone&&<span dir="ltr">{tu.phone}</span>} {tu.account_status!=='active'&&<Badge s={tu.account_status}/>}
    {n>1&&<span className="warnTag">⚠ {n} بلاغات ضده</span>}</div>}
   {r.admin_note&&<div className="note">ملاحظة الإدارة: {r.admin_note}</div>}
   {!fin&&<div className="actions">
    {r.status==='open'&&<button className="ghost" onClick={()=>handleReport(r,'reviewing','قيد المعالجة',{noModal:true})}>بدء المعالجة</button>}
    {ad&&ad.status==='active'&&<button className="warn" onClick={()=>handleReport(r,'hide_ad','إخفاء الإعلان',{text:ad.title})}>إخفاء الإعلان</button>}
    {ad&&ad.status!=='removed'&&<button className="danger" onClick={()=>handleReport(r,'remove_ad','حذف الإعلان',{text:ad.title,danger:true})}>حذف الإعلان</button>}
    {tid&&<button className="warn" onClick={()=>handleReport(r,'warn_user','تحذير المستخدم',{field:'نص التحذير (اختياري، يوجد نص افتراضي)'})}>تحذير المستخدم</button>}
    {tid&&tu&&tu.account_status==='active'&&<button className="danger" onClick={()=>handleReport(r,'suspend_user','إيقاف المستخدم',{text:who(tu)+' — سيتم إخفاء كل إعلاناته',field:'سبب الإيقاف',required:true,danger:true})}>إيقاف المستخدم</button>}
    <button className="ghost" onClick={()=>handleReport(r,'dismiss','إهمال البلاغ',{field:'سبب الإهمال (اختياري)'})}>إهمال</button>
    <button onClick={()=>handleReport(r,'resolve','تمت المعالجة',{noModal:true})}>تمت المعالجة</button>
   </div>}</article>})}</section>}

  {tab==='users'&&<div className="tools"><input className="search" value={pid} onChange={e=>setPid(e.target.value)} placeholder="رقم الـ ID" inputMode="numeric" dir="ltr"/><input className="search" value={ppts} onChange={e=>setPpts(e.target.value)} placeholder="عدد النقاط" inputMode="numeric" dir="ltr"/><button onClick={addPointsById}>إضافة نقاط بالـ ID</button></div>}
  {tab==='users'&&<section>{view.list.map(u=>{const isAdm=(extra.adm||new Set()).has(u.id),n=(extra.cnt||{})[u.id]||0;return <article key={u.id} className="card">
   <div className="line"><b>{who(u)}</b><Badge s={u.account_status}/></div>
   <div className="meta"><span dir="ltr">ID: {u.public_id}</span>{u.phone&&<span dir="ltr">{u.phone}</span>}<span>انضم: {fmt(u.created_at)}</span><span>النقاط: {(extra.bal||{})[u.id]||0}</span>{n>0&&<span className="warnTag">⚠ {n} بلاغ</span>}{isAdm&&<span className="tag">مدير</span>}{u.merchant_tier>0&&(!u.merchant_until||new Date(u.merchant_until)>new Date()?<span className="tag">{u.merchant_tier>1?'تاجر VIP':'تاجر'}{u.merchant_until&&' حتى '+new Date(u.merchant_until).toLocaleDateString('ar-IQ')}</span>:<span className="warnTag">انتهت مميزات التاجر</span>)}</div>
   {u.suspended_reason&&u.account_status==='suspended'&&<div className="note">سبب الإيقاف: {u.suspended_reason}</div>}
   <div className="actions">
    {!isAdm&&u.account_status==='active'&&<button className="danger" onClick={()=>setUserStatus(u,'suspended')}>إيقاف</button>}
    {!isAdm&&u.account_status==='suspended'&&<button onClick={()=>setUserStatus(u,'active')}>تفعيل</button>}
    <button className="warn" onClick={()=>warn(u.id,who(u))}>تحذير</button>
    <button className="ghost" onClick={()=>addPoints(u)}>نقاط</button>
    <button className="ghost" onClick={()=>setTier(u)}>تاجر</button>
    <button className="ghost" onClick={()=>go('ads','all',u.phone||u.display_name||u.id)}>إعلاناته</button>
   </div></article>})}</section>}

  {tab==='support'&&(thread?<section>
   <article className="card"><div className="line"><b>{thread.name}</b><button className="ghost" onClick={()=>setOpenId(null)}>رجوع</button></div></article>
   {thread.messages.map(m=><article key={m.id} className={'card msg'+(m.from_admin?' mine':'')}><small>{m.from_admin?'الدعم':'المستخدم'} — {fmt(m.sent_at)}</small><div>{m.body&&m.body!=='📷 صورة'?m.body:(m.image_path?'':m.body)}</div>{m.image_path&&<SupportImg path={m.image_path}/>}</article>)}
   <article className="card"><textarea value={reply} onChange={e=>setReply(e.target.value)} placeholder="اكتب الرد..."/><div className="actions"><button onClick={()=>sendReply(thread)}>إرسال الرد</button>{thread.ticket_id&&<button className="ghost" onClick={()=>closeTicket(thread,thread.status==='closed'?'open':'closed')}>{thread.status==='closed'?'إعادة فتح':'إغلاق التذكرة'}</button>}</div></article>
  </section>:<section>{view.list.map(t=><article key={t.id} className="card">
   <div className="line"><b>{t.name}</b>{t.status==='closed'&&<span className="badge b-hidden">مغلقة</span>}{t.needsReply&&<span className="badge b-open">بانتظار الرد</span>}</div>
   <p className="desc">{(t.subject?t.subject+' — ':'')+String(t.messages[t.messages.length-1].body||'').slice(0,90)}</p>
   <div className="actions"><button onClick={()=>{setOpenId(t.id);setReply('')}}>فتح المحادثة</button></div></article>)}</section>)}

  {modal&&<Modal m={modal} close={()=>setModal(null)}/>}
  {toast&&<div className={'toast'+(toast.bad?' bad':'')}>{toast.text}</div>}
 </main>
}
createRoot(document.getElementById('root')).render(<App/>);
