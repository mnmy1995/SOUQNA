import React,{useEffect,useState} from 'react';
import{createRoot}from'react-dom/client';
import{createClient}from'@supabase/supabase-js';
import'./style.css';
import NotifyPanel from'./NotifyPanel.jsx';
const url=import.meta.env.VITE_SUPABASE_URL, key=import.meta.env.VITE_SUPABASE_ANON_KEY;
const db=url&&key?createClient(url,key):null;
const TABS=[['ads','الإعلانات'],['reports','البلاغات'],['users','المستخدمون'],['support','الدعم'],['notify','الإشعارات']];
function App(){
 const [session,setSession]=useState(null),[phone,setPhone]=useState('+964'),[otp,setOtp]=useState(''),[sent,setSent]=useState(false),[tab,setTab]=useState('ads'),[rows,setRows]=useState([]),[msg,setMsg]=useState('');
 const [openId,setOpenId]=useState(null),[reply,setReply]=useState('');
 useEffect(()=>{if(!db)return;db.auth.getSession().then(({data})=>setSession(data.session));const{data:{subscription}}=db.auth.onAuthStateChange((_e,s)=>setSession(s));return()=>subscription.unsubscribe()},[]);
 async function login(){setMsg('');try{if(!sent){await db.auth.signInWithOtp({phone});setSent(true);setMsg('تم طلب رمز الدخول');}else{const{data,error}=await db.auth.verifyOtp({phone,token:otp,type:'sms'});if(error)throw error;setSession(data.session);}}catch(e){setMsg(e.message)}}
 async function load(){
  if(!db)return;
  if(tab==='support'){
   const{data,error}=await db.from('support_messages').select('*').order('sent_at',{ascending:false}).limit(500);
   if(error){setMsg(error.message);return}
   const ids=[...new Set((data||[]).map(m=>m.user_id))];
   const names={};
   if(ids.length){const{data:ps}=await db.from('profiles').select('id,display_name,phone').in('id',ids);(ps||[]).forEach(p=>{names[p.id]=p.display_name||p.phone||p.id.slice(0,8)})}
   const map={};
   (data||[]).forEach(m=>{const t=map[m.user_id]||(map[m.user_id]={id:m.user_id,user_id:m.user_id,name:names[m.user_id]||m.user_id.slice(0,8),messages:[],last:m.sent_at});t.messages.unshift(m)});
   const list=Object.values(map).map(t=>({...t,needsReply:!t.messages[t.messages.length-1].from_admin}));
   list.sort((a,b)=>b.last.localeCompare(a.last));
   setRows(list);return;
  }
  if(tab==='users'){
   const{data,error}=await db.from('profiles').select('id,display_name,phone,account_status,created_at').order('created_at',{ascending:false}).limit(100);
   if(error){setMsg(error.message);return}
   const{data:pts}=await db.from('user_points').select('user_id,balance');
   const bal={};(pts||[]).forEach(p=>{bal[p.user_id]=p.balance});
   setRows((data||[]).map(r=>({...r,points:bal[r.id]||0})));return;
  }
  if(tab==='notify'){setRows([]);return}
  const q=tab==='ads'?db.from('ads').select('*').order('created_at',{ascending:false}).limit(100):db.from('reports').select('*').order('created_at',{ascending:false}).limit(100);
  const{data,error}=await q;if(error)setMsg(error.message);else setRows(data||[])
 }
 useEffect(()=>{if(session)load()},[session,tab]);
 async function moderate(id,status){const{error}=await db.from('ads').update({status,moderation_reason:status==='rejected'?'يرجى مراجعة تفاصيل الإعلان':null,moderated_by:session.user.id,moderated_at:new Date().toISOString()}).eq('id',id);setMsg(error?error.message:'تم تحديث الحالة');load()}
 async function addPoints(id){const n=Number(prompt('عدد النقاط (رقم سالب للخصم)','50'));if(!n)return;const{error}=await db.rpc('admin_add_points',{p_user:id,p_amount:n});setMsg(error?error.message:'تم تحديث النقاط');load()}
 async function sendReply(userId){const body=reply.trim();if(!body)return;const{error}=await db.from('support_messages').insert({user_id:userId,sender_id:session.user.id,from_admin:true,body});if(error){setMsg(error.message);return}setReply('');setMsg('تم إرسال الرد');load()}
 if(!db)return <main><h1>لوحة سوقنا</h1><p>أضف VITE_SUPABASE_URL و VITE_SUPABASE_ANON_KEY في إعدادات البيئة.</p></main>;
 if(!session)return <main className="login"><h1>سوقنا — الإدارة</h1><input value={phone} onChange={e=>setPhone(e.target.value)} placeholder="رقم الهاتف"/>{sent&&<input value={otp} onChange={e=>setOtp(e.target.value)} placeholder="رمز OTP"/>}<button onClick={login}>{sent?'تحقق':'إرسال الرمز'}</button><p>{msg}</p></main>;
 const thread=tab==='support'?rows.find(r=>r.user_id===openId):null;
 return <main><header><h1>لوحة إدارة سوقنا</h1><button onClick={()=>db.auth.signOut()}>خروج</button></header>
  <nav>{TABS.map(([v,l])=><button key={v} className={tab===v?'active':''} onClick={()=>{setTab(v);setOpenId(null)}}>{l}</button>)}</nav>
  <p>{msg}</p>
  {tab==='notify'&&<NotifyPanel db={db} setMsg={setMsg}/>}
  {tab==='support'&&thread&&<section>
   <article><b>{thread.name}</b><div className="actions"><button onClick={()=>setOpenId(null)}>رجوع</button></div></article>
   {thread.messages.map(m=><article key={m.id} style={{background:m.from_admin?'#eef':'#fff'}}><small>{m.from_admin?'الدعم':'المستخدم'} — {new Date(m.sent_at).toLocaleString('ar-IQ')}</small><div>{m.body}</div></article>)}
   <article><textarea style={{width:'100%',minHeight:80}} value={reply} onChange={e=>setReply(e.target.value)} placeholder="اكتب الرد..."/><div className="actions"><button onClick={()=>sendReply(thread.user_id)}>إرسال الرد</button></div></article>
  </section>}
  {!(tab==='support'&&thread)&&tab!=='notify'&&<section>{rows.map(r=><article key={r.id}>
   {tab==='support'?<><b>{r.name}</b>{r.needsReply&&<small style={{color:'#e8452c'}}> بانتظار الرد</small>}<small>{r.messages[r.messages.length-1].body.slice(0,60)}</small><div className="actions"><button onClick={()=>{setOpenId(r.user_id);setReply('')}}>فتح المحادثة</button></div></>
   :<><b>{r.title||r.reason||r.display_name||r.phone||r.id}</b><small>{r.status||r.account_status||r.created_at}</small>
    {tab==='users'&&<><small>النقاط: {r.points}</small><div className="actions"><button onClick={()=>addPoints(r.id)}>إضافة / خصم نقاط</button></div></>}
    {tab==='ads'&&<div className="actions"><button onClick={()=>moderate(r.id,'active')}>قبول</button><button className="danger" onClick={()=>moderate(r.id,'rejected')}>رفض</button><button onClick={()=>moderate(r.id,'hidden')}>إخفاء</button></div>}</>}
  </article>)}</section>}</main>
}
createRoot(document.getElementById('root')).render(<App/>);
