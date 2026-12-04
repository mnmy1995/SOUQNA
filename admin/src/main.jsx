import React,{useEffect,useState} from 'react';
import{createRoot}from'react-dom/client';
import{createClient}from'@supabase/supabase-js';
import'./style.css';
import NotifyPanel from'./NotifyPanel.jsx';
const url=import.meta.env.VITE_SUPABASE_URL, key=import.meta.env.VITE_SUPABASE_ANON_KEY;
const db=url&&key?createClient(url,key):null;
function App(){
 const [session,setSession]=useState(null),[phone,setPhone]=useState('+964'),[otp,setOtp]=useState(''),[sent,setSent]=useState(false),[tab,setTab]=useState('ads'),[rows,setRows]=useState([]),[msg,setMsg]=useState('');
 useEffect(()=>{if(!db)return;db.auth.getSession().then(({data})=>setSession(data.session));const{data:{subscription}}=db.auth.onAuthStateChange((_e,s)=>setSession(s));return()=>subscription.unsubscribe()},[]);
 async function login(){setMsg('');try{if(!sent){await db.auth.signInWithOtp({phone});setSent(true);setMsg('تم طلب رمز الدخول');}else{const{data,error}=await db.auth.verifyOtp({phone,token:otp,type:'sms'});if(error)throw error;setSession(data.session);}}catch(e){setMsg(e.message)}}
 async function load(){if(!db)return;if(tab==='notify'){setRows([]);return}let q=tab==='ads'?db.from('ads').select('*').order('created_at',{ascending:false}).limit(100):tab==='reports'?db.from('reports').select('*').order('created_at',{ascending:false}).limit(100):db.from('profiles').select('id,display_name,phone,account_status,created_at').order('created_at',{ascending:false}).limit(100);const{data,error}=await q;if(error)setMsg(error.message);else setRows(data||[])}
 useEffect(()=>{if(session)load()},[session,tab]);
 async function moderate(id,status){const{error}=await db.from('ads').update({status,moderation_reason:status==='rejected'?'يرجى مراجعة تفاصيل الإعلان':null,moderated_by:session.user.id,moderated_at:new Date().toISOString()}).eq('id',id);setMsg(error?error.message:'تم تحديث الحالة');load()}
 if(!db)return <main><h1>لوحة سوقنا</h1><p>أضف VITE_SUPABASE_URL و VITE_SUPABASE_ANON_KEY في إعدادات البيئة.</p></main>;
 if(!session)return <main className="login"><h1>سوقنا — الإدارة</h1><input value={phone} onChange={e=>setPhone(e.target.value)} placeholder="رقم الهاتف"/>{sent&&<input value={otp} onChange={e=>setOtp(e.target.value)} placeholder="رمز OTP"/>}<button onClick={login}>{sent?'تحقق':'إرسال الرمز'}</button><p>{msg}</p></main>;
 return <main><header><h1>لوحة إدارة سوقنا</h1><button onClick={()=>db.auth.signOut()}>خروج</button></header><nav>{[['ads','الإعلانات'],['reports','البلاغات'],['users','المستخدمون'],['notify','الإشعارات']].map(([v,l])=><button className={tab===v?'active':''} onClick={()=>setTab(v)}>{l}</button>)}</nav><p>{msg}</p>{tab==='notify'&&<NotifyPanel db={db} setMsg={setMsg}/>}<section>{rows.map(r=><article key={r.id}><b>{r.title||r.reason||r.display_name||r.phone||r.id}</b><small>{r.status||r.account_status||r.created_at}</small>{tab==='ads'&&<div className="actions"><button onClick={()=>moderate(r.id,'active')}>قبول</button><button className="danger" onClick={()=>moderate(r.id,'rejected')}>رفض</button><button onClick={()=>moderate(r.id,'hidden')}>إخفاء</button></div>}</article>)}</section></main>
}
createRoot(document.getElementById('root')).render(<App/>);
