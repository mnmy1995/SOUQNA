import React,{useState} from 'react';
export default function NotifyPanel({db,setMsg}){
 const [title,setTitle]=useState(''),[body,setBody]=useState(''),[target,setTarget]=useState('all'),[phone,setPhone]=useState(''),[busy,setBusy]=useState(false);
 async function send(){
  setMsg('');
  const t=title.trim();if(!t){setMsg('اكتب عنوان الإشعار');return}
  let userId=null;
  if(target==='user'){
   const p=phone.trim();if(!p){setMsg('اكتب رقم هاتف المستخدم');return}
   const{data,error}=await db.from('profiles').select('id,display_name,phone').ilike('phone','%'+p.replace(/^\+?964/,'').replace(/^0/,'')+'%').limit(2);
   if(error){setMsg(error.message);return}
   if(!data||data.length!==1){setMsg(data&&data.length>1?'أكثر من مستخدم يطابق الرقم، اكتب الرقم كاملاً':'لم يتم العثور على المستخدم');return}
   userId=data[0].id;
  }else if(!confirm('سيصل هذا الإشعار لجميع المستخدمين. متأكد؟'))return;
  setBusy(true);
  const{data,error}=await db.rpc('admin_send_notification',{p_title:t,p_body:body.trim(),p_user:userId});
  setBusy(false);
  if(error){setMsg(error.message);return}
  setMsg('تم الإرسال إلى '+data+' مستخدم');setTitle('');setBody('');
 }
 return <section><article>
  <b>إرسال إشعار / إعلان</b>
  <select value={target} onChange={e=>setTarget(e.target.value)} style={{width:'100%',padding:8,margin:'8px 0'}}>
   <option value="all">جميع المستخدمين</option><option value="user">مستخدم محدد (برقم الهاتف)</option></select>
  {target==='user'&&<input style={{width:'100%',margin:'4px 0'}} value={phone} onChange={e=>setPhone(e.target.value)} placeholder="رقم هاتف المستخدم مثل 07701234567"/>}
  <input style={{width:'100%',margin:'4px 0'}} value={title} onChange={e=>setTitle(e.target.value)} maxLength={80} placeholder="عنوان الإشعار"/>
  <textarea style={{width:'100%',minHeight:100,margin:'4px 0'}} value={body} onChange={e=>setBody(e.target.value)} maxLength={500} placeholder="نص الإشعار..."/>
  <div className="actions"><button disabled={busy} onClick={send}>{busy?'جاري الإرسال...':'إرسال'}</button></div>
 </article></section>
}
