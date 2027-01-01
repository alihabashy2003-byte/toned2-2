// Gym desk: roles, door check-in, classes, payments, reports. Needs team.sql.
(()=>{let M,box,tab,cam,timer;
const T=(a,b)=>L(a,b),E=v=>h_(String(v??'')),$i=id=>document.getElementById(id);
const rpc=async(f,a)=>{const r=await sb.rpc(f,a);if(r.error){toast(r.error.message);throw r.error}return r.data};
const btn=(t,on,c='w')=>`<button class="btn ${c}" style="margin-top:8px" data-a="${on}">${t}</button>`;
const inp=(id,ph,type='text')=>`<input id="${id}" type="${type}" placeholder="${ph}" style="margin-top:8px">`;
const TABS={owner:['scan','members','classes','reports','team'],reception:['scan','members','classes'],trainer:['classes'],member:['pass','classes']};
const NAMES={scan:['Check-in','الدخول'],pass:['My pass','كارنيه الدخول'],members:['Members','الأعضاء'],classes:['Classes','الحصص'],reports:['Reports','التقارير'],team:['Team','الفريق']};
function stop(){clearInterval(timer);if(cam){const c=cam;cam=null;c.stop().catch(()=>{})}}
async function open(){if(!sb||!ME)return toast(T('Sign in first','سجل دخول الأول'));M=await rpc('g_me');
 if(!M?.role)return alert(T('Join or create a gym first. Your staff code: ','انضم لجيم الأول. كود الموظف: ')+(M?.code||''));
 box.hidden=false;go(TABS[M.role][0])}
async function go(t){stop();tab=t;
 const logo=safeLogo(M.logo)?`<img src="${M.logo}" alt="" style="height:36px;border-radius:8px">`:'';
 box.innerHTML=`<div class="row sp"><span class="row">${logo}<b>${E(M.name)}</b></span><button class="btn g s" data-a="close">✕</button></div>
 <div class="row" style="flex-wrap:wrap;margin:12px 0">${TABS[M.role].map(x=>`<button class="btn s ${x==t?'w':'g'}" data-a="tab:${x}">${T(...NAMES[x])}</button>`).join('')}</div><div id="dk"></div>`;
 const o=$i('dk'),put=h=>{if(tab==t)o.innerHTML=h};
 if(t=='pass'){const draw=async()=>{const q=qrcode(0,'M');q.addData('TG:'+await rpc('g_qr'));q.make();put(`<div class="card" style="text-align:center"><div style="background:#fff;border-radius:16px;padding:8px;max-width:300px;margin:auto">${q.createSvgTag({cellSize:6,margin:12,scalable:true})}</div><p>${T('Show this at reception. It changes every minute.','وريه للاستقبال. بيتغير كل دقيقة.')}</p>${M.instapay?`<p>InstaPay: <b dir="ltr" style="user-select:all">${E(M.instapay)}</b></p>`:''}</div>`)};await draw();timer=setInterval(draw,50000)}
 if(t=='scan'){put(`<div id="rd" style="max-width:420px;margin:auto"></div>`);cam=new Html5Qrcode('rd');
  cam.start({facingMode:'environment'},{fps:10,qrbox:240},scanned).catch(()=>toast(T('Camera blocked','الكاميرا مقفولة')))}
 if(t=='members'){const l=await rpc('g_members');put(l.map(m=>{const d=m.days,c=d==null||d<0?'#e5484d':d<=7?'#f5a623':'#2fbf71';
  const msg=`${M.name}: ${m.name}, ${d<0?'your membership expired':'your membership ends'} ${m.ends}. ${M.instapay?'InstaPay: '+M.instapay:''}`;
  return `<div class="card"><div class="row sp"><b>${E(m.name)}</b><b style="color:${c}">${d==null?'—':d<0?T('Expired','منتهي'):d+' '+T('days','يوم')}</b></div><div class="row">${btn(T('Renew','جدد'),'renew:'+m.id)}${m.phone&&m.ends?`<a class="btn g" style="margin-top:8px" target="_blank" rel="noopener" href="${E(wa(m.phone,msg))}">WhatsApp</a>`:''}</div><div id="r${m.id}"></div></div>`}).join('')||T('No members yet','لسه مفيش أعضاء'))}
 if(t=='classes'){const l=await rpc('g_classes');const add=['owner','trainer'].includes(M.role)?`<div class="card">${inp('ct',T('Class name','اسم الحصة'))}${inp('cw','','datetime-local')}${inp('cs',T('Seats','الأماكن'),'number')}${btn(T('Add class','أضف حصة'),'addclass')}</div>`:'';
  put(add+l.map(c=>`<div class="card"><b>${E(c.title)}</b><p>${new Date(c.starts).toLocaleString()} · ${Math.min(c.taken,c.seats)}/${c.seats}${c.taken>c.seats?' +'+(c.taken-c.seats)+' '+T('waiting','انتظار'):''}</p>${M.role!='member'?'':c.pos?`<p>${c.pos>c.seats?T('Waitlist #','انتظار رقم ')+(c.pos-c.seats):T('Booked ✓','محجوز ✓')}</p>${btn(T('Cancel','الغاء'),'book:'+c.id+':0','g')}`:btn(c.taken<c.seats?T('Book','احجز'):T('Join waitlist','قائمة الانتظار'),'book:'+c.id+':1')}</div>`).join(''))}
 if(t=='reports'){const r=await rpc('g_report');put([[T('Active members','أعضاء فعالين'),r.active],[T('Expiring in 7 days','بينتهوا خلال ٧ أيام'),r.expiring],[T('Check-ins today','دخول النهارده'),r.today],[T('Revenue this month (EGP)','إيراد الشهر'),r.month],[T('Busiest hour','أزحم ساعة'),r.hour==null?'—':r.hour+':00']].map(([a,v])=>`<div class="card row sp"><span>${a}</span><b style="font-size:24px">${E(v)}</b></div>`).join('')+`<div class="card"><b>${T('Not seen in 14 days','غايبين من ١٤ يوم')}</b><p>${r.absent.map(E).join('، ')||'—'}</p></div>`)}
 if(t=='team')put(`<div class="card"><p>${T('Ask your staff for their code (shown below on their account).','خد الكود من الموظف.')}</p>${inp('sc',T('Staff code','كود الموظف'))}<select id="sr" style="margin-top:8px"><option value="reception">${T('Reception','استقبال')}</option><option value="trainer">${T('Trainer','مدرب')}</option><option value="">${T('Remove','إزالة')}</option></select>${btn(T('Save role','احفظ'),'staff')}</div><div class="card">${inp('ip',T('InstaPay number or handle','رقم انستاباي'))}${btn(T('Save','احفظ'),'pay')}</div>`),M.instapay&&($i('ip').value=M.instapay);
 if(tab==t&&t!='scan')o.insertAdjacentHTML('beforeend',`<p style="opacity:.6">${T('Your code','الكود بتاعك')}: <b style="user-select:all">${E(M.code)}</b></p>`)}
async function scanned(text){if(!cam||!text.startsWith('TG:'))return;stop();let r=null;try{r=await rpc('g_scan',{t:text.slice(3)})}catch(e){}
 const d=r?.left,ok=d!=null&&d>=0,c=!ok?'#c62828':d<7?'#b26a00':'#157f3f';navigator.vibrate?.(ok?120:[200,100,200]);
 $i('dk').innerHTML=`<div data-a="tab:scan" style="position:fixed;inset:0;z-index:5;background:${c};color:#fff;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding:24px"><div style="font-size:120px;line-height:1">${ok?'✓':'✕'}</div><h1>${r?E(r.name):T('Code not valid','الكود غير صالح')}</h1><h2>${!r?T('Ask the member to reopen their pass','خليه يفتح الكارنيه تاني'):ok?T('Valid','ساري')+' · '+d+' '+T('days left','يوم باقي'):T('Membership expired','الاشتراك منتهي')}</h2><p>${T('Tap for next scan','اضغط للي بعده')}</p></div>`}
async function act(a){const[k,id,v]=a.split(':'),val=x=>$i(x).value;
 if(k=='close'){stop();box.hidden=true}
 else if(k=='tab')go(id)
 else if(k=='renew')$i('r'+id).innerHTML=inp('d'+id,T('Days','أيام'),'number')+inp('m'+id,T('Amount EGP','المبلغ'),'number')+`<select id="h${id}" style="margin-top:8px"><option>Cash</option><option>InstaPay</option><option>Vodafone Cash</option></select>`+btn(T('Confirm payment','أكد الدفع'),'paid:'+id)
 else{if(k=='paid'){if(!(+val('d'+id)>0))return toast(T('Enter days','اكتب الأيام'));await rpc('g_renew',{c:id,d:+val('d'+id),amt:+val('m'+id)||0,how:val('h'+id)})}
  if(k=='addclass'){if(!val('ct')||!val('cw')||!(+val('cs')>0))return toast(T('Fill all fields','املأ كل الخانات'));await rpc('g_class_add',{t:val('ct'),w:new Date(val('cw')).toISOString(),n:+val('cs')})}
  if(k=='book')await rpc('g_book',{c:id,yes:v=='1'});
  if(k=='staff')await rpc('g_staff_set',{c:val('sc'),r:val('sr')});
  if(k=='pay'){await rpc('g_pay_set',{v:val('ip')});M.instapay=val('ip')}
  toast('✓');go(tab)}}
document.body.insertAdjacentHTML('beforeend',`<div id="desk" hidden style="position:fixed;inset:0;overflow:auto;padding:16px;z-index:25;background:Canvas;color:CanvasText"></div><button class="btn w" id="deskbtn" style="position:fixed;bottom:calc(150px + env(safe-area-inset-bottom,0px));inset-inline-end:12px;z-index:20;width:auto">Gym</button>`);
box=$i('desk');$i('deskbtn').onclick=()=>open().catch(()=>{});
box.addEventListener('click',e=>{const b=e.target.closest('[data-a]');if(b)act(b.dataset.a)?.catch?.(()=>{})});
})();
