import React,{useEffect,useState,useCallback} from 'react';

const TIERS=[[0,'بدون مميزات'],[1,'تاجر'],[2,'تاجر VIP']];
const EMPTY={points:'',price_iqd:'',merchant_tier:0,duration_days:'',sort_order:'',is_active:true};
const digits=v=>Number(String(v??'').replace(/\D/g,''))||0;
const daysText=d=>!d?'بدون انتهاء':d%365===0?(d/365===1?'سنة':d/365+' سنوات'):d%30===0?(d/30===1?'شهر':d/30+' أشهر'):d+' يوم';

export default function TopupPanel({db,say}){
 const[list,setList]=useState([]),[loading,setLoading]=useState(true),[edits,setEdits]=useState({});
 const[draft,setDraft]=useState(EMPTY),[pid,setPid]=useState(''),[sel,setSel]=useState(''),[busy,setBusy]=useState(false);

 const load=useCallback(async()=>{
  setLoading(true);
  const{data,error}=await db.from('topup_packages').select('*').order('sort_order',{ascending:true}).order('points',{ascending:true});
  if(error)say(error.message+' — تأكد إنك شغّلت ملف 006 بـ SQL Editor',true);
  setList(data||[]);setEdits({});setLoading(false);
 },[db]);
 useEffect(()=>{load()},[load]);

 const[wa,setWa]=useState(''),[waBusy,setWaBusy]=useState(false);
 useEffect(()=>{(async()=>{
  const{data}=await db.from('app_settings').select('value').eq('key','topup_whatsapp').maybeSingle();
  if(data)setWa(data.value||'');
 })()},[db]);
 async function saveWa(){
  let d=wa.replace(/\D/g,'');
  if(d.startsWith('00'))d=d.slice(2);
  if(d.startsWith('0'))d='964'+d.slice(1);
  if(d.length<11||d.length>15){say('رقم الواتساب غير صحيح (مثال 07718561697)',true);return}
  setWaBusy(true);
  const{error}=await db.from('app_settings').upsert({key:'topup_whatsapp',value:wa.trim(),updated_at:new Date().toISOString()});
  setWaBusy(false);
  if(error){say(error.message+' — تأكد إنك شغّلت ملف 007 بـ SQL Editor',true);return}
  say('تم حفظ رقم الواتساب');
 }

 const val=(p,k)=>edits[p.id]&&k in edits[p.id]?edits[p.id][k]:p[k];
 const setField=(p,k,v)=>setEdits(e=>({...e,[p.id]:{...(e[p.id]||{}),[k]:v}}));

 function body(src){
  const points=digits(src.points),price=digits(src.price_iqd),tier=Number(src.merchant_tier)||0,days=digits(src.duration_days);
  if(!points){say('اكتب عدد النقاط',true);return null}
  if(tier>0&&!days){say('حدد مدة المميزات بالأيام (مثال 30 أو 180)',true);return null}
  return{points,price_iqd:price,merchant_tier:tier,duration_days:tier>0?days:null,sort_order:digits(src.sort_order),is_active:!!src.is_active};
 }
 async function save(p){
  const b=body({...p,...(edits[p.id]||{})});if(!b)return;
  const{error}=await db.from('topup_packages').update(b).eq('id',p.id);
  if(error){say(error.message,true);return}
  say('تم حفظ الباقة');load();
 }
 async function remove(p){
  if(!confirm('حذف باقة '+p.points+' نقطة؟'))return;
  const{error}=await db.from('topup_packages').delete().eq('id',p.id);
  if(error){say(error.message,true);return}
  say('تم الحذف');load();
 }
 async function add(){
  const b=body(draft);if(!b)return;
  if(!b.sort_order)b.sort_order=(list.reduce((m,x)=>Math.max(m,x.sort_order||0),0))+1;
  const{error}=await db.from('topup_packages').insert(b);
  if(error){say(error.message,true);return}
  say('تمت إضافة الباقة');setDraft(EMPTY);load();
 }
 async function charge(){
  const id=digits(pid),pk=list.find(x=>String(x.id)===String(sel));
  if(!id||!pk){say('اكتب رقم الـ ID واختر الباقة',true);return}
  const extra=pk.merchant_tier>0?('\n+ تفعيل '+(pk.merchant_tier>1?'تاجر VIP':'تاجر')+' لمدة '+daysText(pk.duration_days)):'';
  if(!confirm('شحن '+pk.points+' نقطة للمستخدم رقم '+id+extra+'؟'))return;
  setBusy(true);
  const a=await db.rpc('admin_add_points_by_id',{p_public_id:id,p_points:pk.points});
  if(a.error){setBusy(false);say(a.error.message,true);return}
  if(pk.merchant_tier>0){
   const b=await db.rpc('admin_set_merchant_by_public_id',{p_public_id:id,p_tier:pk.merchant_tier,p_days:pk.duration_days});
   if(b.error){setBusy(false);say('النقاط انضافت، لكن تفعيل التاجر فشل: '+b.error.message,true);return}
  }
  setBusy(false);setPid('');say('تم الشحن'+(pk.merchant_tier>0?' وتفعيل المميزات':''));
 }

 const fields=(src,set)=><div className="pkgGrid">
  <div><label>عدد النقاط</label><input inputMode="numeric" value={src.points} onChange={e=>set('points',e.target.value)}/></div>
  <div><label>السعر (دينار)</label><input inputMode="numeric" value={src.price_iqd} onChange={e=>set('price_iqd',e.target.value)}/></div>
  <div><label>المميزات</label><select value={src.merchant_tier} onChange={e=>set('merchant_tier',Number(e.target.value))}>{TIERS.map(([v,l])=><option key={v} value={v}>{l}</option>)}</select></div>
  <div><label>مدة المميزات (أيام)</label><input inputMode="numeric" disabled={!Number(src.merchant_tier)} placeholder="30 = شهر ، 180 = 6 أشهر" value={Number(src.merchant_tier)?(src.duration_days??''):''} onChange={e=>set('duration_days',e.target.value)}/></div>
  <div><label>الترتيب</label><input inputMode="numeric" value={src.sort_order} onChange={e=>set('sort_order',e.target.value)}/></div>
  <div><label>الحالة</label><select value={src.is_active?'1':'0'} onChange={e=>set('is_active',e.target.value==='1')}><option value="1">ظاهرة</option><option value="0">مخفية</option></select></div>
 </div>;

 return <section>
  <article className="card"><b>رقم واتساب شحن النقاط</b>
   <p className="muted">هذا الرقم يظهر للمستخدمين بنافذة الشحن، ويفتح عليه واتساب. التغيير يطبّق فوراً بدون تحديث التطبيق.</p>
   <input inputMode="tel" dir="ltr" value={wa} onChange={e=>setWa(e.target.value)} placeholder="07718561697"/>
   <button disabled={waBusy} onClick={saveWa}>{waBusy?'...':'حفظ الرقم'}</button>
  </article>

  <article className="card"><b>شحن نقاط لمستخدم</b>
   <p className="muted">بعد ما يدفع بواتساب: اكتب رقم الـ ID مالته واختر الباقة. تنضاف النقاط وتتفعل مميزات التاجر أوتوماتيك للمدة المحددة، وتختفي لحالها بعد انتهائها.</p>
   <input inputMode="numeric" value={pid} onChange={e=>setPid(e.target.value)} placeholder="رقم ID المستخدم (مثال 94945)"/>
   <select value={sel} onChange={e=>setSel(e.target.value)}>
    <option value="">اختر الباقة</option>
    {list.map(p=><option key={p.id} value={p.id}>{p.points} نقطة — {Number(p.price_iqd).toLocaleString('en')} د{p.merchant_tier>0?' — '+(p.merchant_tier>1?'تاجر VIP':'تاجر')+' ('+daysText(p.duration_days)+')':''}</option>)}
   </select>
   <button disabled={busy} onClick={charge}>{busy?'...':'شحن وتفعيل'}</button>
  </article>

  <article className="card"><b>إضافة باقة جديدة</b>
   {fields(draft,(k,v)=>setDraft(d=>({...d,[k]:v})))}
   <button onClick={add}>+ إضافة الباقة</button>
  </article>

  {loading&&<p className="muted">جاري التحميل...</p>}
  {list.map(p=><article key={p.id} className="card" style={{opacity:val(p,'is_active')?1:.55}}>
   <div className="line"><b>{p.points} نقطة — {Number(p.price_iqd).toLocaleString('en')} دينار</b>
    {p.merchant_tier>0&&<span className="tag">{p.merchant_tier>1?'تاجر VIP':'تاجر'} • {daysText(p.duration_days)}</span>}</div>
   {fields({...p,...(edits[p.id]||{})},(k,v)=>setField(p,k,v))}
   <div className="actions">
    <button disabled={!edits[p.id]} onClick={()=>save(p)}>حفظ التعديل</button>
    <button className="danger" onClick={()=>remove(p)}>حذف</button>
   </div></article>)}
 </section>
}
