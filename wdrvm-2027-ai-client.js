(function(){
"use strict";
const byId=id=>document.getElementById(id);
let livePc=null,liveMic=null,liveChannel=null,liveAudioContext=null,liveRecordDestination=null,liveRecorder=null,liveChunks=[],liveCanvasStream=null,liveMode=null,localRecognition=null;
const edgeUrl="https://wttcukddngyxccldksrx.supabase.co/functions/v1/wdrvm-ai";
const promoScript="مرحباً بكم في دبليو آر دي في إم، منصة الإدارة الصناعية الذكية. تجمع بيانات الإنتاج والآلات والصيانة والموارد البشرية والمخزون والجودة والطاقة والتكاليف في رؤية تشغيلية واحدة. تساعد الإدارة على متابعة الأعطال وتحليل المؤشرات وفهم أسباب الهدر والتخطيط للطاقة الإنتاجية. وتقدم تحليلات تشغيلية وخططاً سنوية وسيناريوهات مالية مبنية على بيانات المنشأة الفعلية. دبليو آر دي في إم، رؤية أوضح، وقرارات صناعية قابلة للقياس.";
function status(s){const x=byId("e27-status");if(x)x.textContent=s;const y=byId("e27-answer");if(y&&s.startsWith("خطأ"))y.textContent=s}
function ready(){return typeof supabaseClient!=="undefined"&&cloudUser&&cloudOrg}
async function analyze(){
 const question=(byId("e27-problem")?.value||"").trim();if(!question)return status("اكتب المشكلة أولاً.");
 const b=byId("e27-analyze");if(b)b.disabled=true;
 status("يجري تحليل المشكلة وربطها بسجلات المنشأة…");
 let cloudAnswer="",cloudFailure="";
 try{
  if(ready()){
   const localDb=(typeof db!=="undefined"&&db)||{};
   const summary={
    production:(localDb.production||[]).slice(-30),
    faults:(localDb.faults||[]).slice(-30),
    machines:(localDb.machines||[]).slice(-30),
    materials:(localDb.materials||[]).slice(-30),
    finance:(localDb.finance||[]).slice(-30),
    energy:(localDb.energy||[]).slice(-30)
   };
   const prompt="أنت مستشار صناعي لمنشأة واحدة. حلل المشكلة بالاستناد إلى ملخص السجلات، وميّز الحقائق عن الافتراضات، وقدّم أسباباً محتملة وخطوات آمنة قابلة للقياس ومؤشرات متابعة. لا تدّع بيانات غير موجودة ولا تصدر أوامر للآلات. المشكلة: "+question+"\\nملخص السجلات: "+JSON.stringify(summary);
   const {data,error}=await supabaseClient.functions.invoke("wdrvm-ai",{body:{action:"analyze",org_id:cloudOrg,question}});
   if(error)throw error;
   if(data?.error)throw new Error(data.error);
   cloudAnswer=(data?.answer||"").trim();
   if(!cloudAnswer)throw new Error("وصل رد فارغ من محرك الذكاء الاصطناعي.");
  }else cloudFailure="الجلسة السحابية غير جاهزة";
 }catch(e){cloudFailure=e?.message||"تعذر الاتصال بالمزود السحابي";}
 try{
  if(cloudAnswer){
   byId("e27-answer").textContent=cloudAnswer+"\\n\\nالمحرك: WDRVM Cloud AI | المنشأة: "+cloudOrg;
   if(window.speechSynthesis){const u=new SpeechSynthesisUtterance(cloudAnswer);u.lang="ar-SA";u.rate=.94;window.speechSynthesis.cancel();window.speechSynthesis.speak(u)}
   status("تم التحليل بنجاح عبر محرك الذكاء الاصطناعي السحابي.");
  }else{
   const engine=window.WDRVMInternalEngine;
   if(!engine||typeof engine.analyze!=="function")throw new Error("المحرك الصناعي الداخلي غير محمّل.");
   const internalAnswer=engine.analyze(question);
   const result=internalAnswer+"\\n\\nــــــــــــــــــــــــ\\nوضع الاستجابة: العقل الصناعي الداخلي WDRVM. هذا تحليل هندسي محلي مبني على قواعد وحسابات وسجلات المنشأة، وليس إجابة مولدة من نموذج لغوي سحابي. تعذر المزود السحابي: "+cloudFailure+".";
   byId("e27-answer").textContent=result;
   if(window.speechSynthesis){const u=new SpeechSynthesisUtterance(result);u.lang="ar-SA";u.rate=.92;window.speechSynthesis.cancel();window.speechSynthesis.speak(u)}
   status("اكتمل التحليل عبر العقل الصناعي الداخلي. الخدمة السحابية غير متاحة حالياً، لكن المستشار يعمل.");
  }
 }catch(e){status("تعذر التحليل: "+(e.message||"خطأ غير معروف"));}
 finally{if(b)b.disabled=false}
}
function setButtons(active){
 ["e27-play","e27-stop","e27-record","e27-live-chat"].forEach(id=>{const x=byId(id);if(x)x.disabled=active&&id!=="e27-stop"});
}
async function waitIce(pc){
 if(pc.iceGatheringState==="complete")return;
 await new Promise((resolve,reject)=>{
  const timer=setTimeout(()=>{cleanup();reject(new Error("انتهت مهلة تجهيز اتصال الصوت."))},12000);
  const check=()=>{if(pc.iceGatheringState==="complete"){cleanup();resolve()}};
  const cleanup=()=>{clearTimeout(timer);pc.removeEventListener("icegatheringstatechange",check)};
  pc.addEventListener("icegatheringstatechange",check);
 });
}
function eventText(event){
 try{
  const x=JSON.parse(event.data);
  if(x.type==="error"){status("خطأ صوتي: "+(x.error?.message||"تعذر إكمال المحادثة."));return}
  if(x.type==="session.started"){
   status(liveMode==="promo"?"محرك GPT-Live بدأ التعليق الصوتي.":"المستشار السحابي متصل. تحدث الآن.");
   if(liveMode==="promo"&&liveChannel&&liveChannel.readyState==="open"){
    liveChannel.send(JSON.stringify({type:"session.commentary.append",event_id:"wdrvm_promo_"+crypto.randomUUID(),delegation_id:null,content:"يرجى إلقاء التعليق الصوتي التعريفي التالي كاملاً بصوت عربي واضح واحترافي وبنبرة مؤسسية هادئة، دون اختصار أو إضافة معلومات: "+promoScript}));
   }
  }
  if(x.type==="session.output_transcript.delta"||x.type==="session.input_transcript.delta"){
   const a=byId("e27-answer");if(a){
    if(!a.dataset.liveTranscript){a.textContent="";a.dataset.liveTranscript="1"}
    a.textContent+=(x.type==="session.input_transcript.delta"?"\nأنت: ":"\nالمستشار: ")+(x.delta||"");
   }
  }
  if(x.type==="session.output_audio.delta"&&liveMode==="promo")status("يتم توليد الصوت السحابي وتسجيله عند بدء التسجيل.");
  if(x.type==="session.input_audio.speech_started")status("أستمع إليك…");
  if(x.type==="session.input_audio.speech_stopped")status("أحلل سؤالك الصوتي…");
 }catch(_){}
}
async function connectLive(mode,question){
 if(!ready())throw new Error("اتصال المنشأة السحابي غير جاهز.");
 if(!navigator.mediaDevices||!window.RTCPeerConnection)throw new Error("المتصفح لا يدعم الاتصال الصوتي المباشر. استخدم Chrome على HTTPS.");
 await disconnect(false);
 liveMode=mode;setButtons(true);
 status(mode==="promo"?"يجري الاتصال بمحرك الصوت السحابي لإنتاج التعليق…":"يجري الاتصال بالمستشار الصناعي الصوتي…");
 livePc=new RTCPeerConnection();
 const remoteAudio=document.createElement("audio");remoteAudio.autoplay=true;remoteAudio.playsInline=true;remoteAudio.muted=false;
 document.body.appendChild(remoteAudio);
 livePc.ontrack=async e=>{
  const stream=e.streams?.[0]||new MediaStream([e.track]);remoteAudio.srcObject=stream;
  try{
   liveAudioContext=liveAudioContext||new AudioContext();
   if(liveAudioContext.state==="suspended")await liveAudioContext.resume();
   const source=liveAudioContext.createMediaStreamSource(stream);
   liveRecordDestination=liveAudioContext.createMediaStreamDestination();
   source.connect(liveRecordDestination);
   await remoteAudio.play();
   remoteAudio.dataset.connected="1";
  }catch(err){status("تم الاتصال لكن تعذر تشغيل الصوت: "+err.message)}
 };
 if(mode==="chat"){
  liveMic=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:true,noiseSuppression:true,autoGainControl:true}});
  liveMic.getTracks().forEach(t=>livePc.addTrack(t,liveMic));
 }else{
  livePc.addTransceiver("audio",{direction:"recvonly"});
 }
 liveChannel=livePc.createDataChannel("oai-events");
 liveChannel.onmessage=eventText;
 liveChannel.onopen=()=>{status(mode==="promo"?"قناة GPT-Live جاهزة؛ يجري تشغيل التعليق الافتتاحي…":"المستشار الصوتي جاهز للاستماع.");};
 const offer=await livePc.createOffer();await livePc.setLocalDescription(offer);await waitIce(livePc);
 const session=await supabaseClient.auth.getSession();const token=session.data?.session?.access_token;
 if(!token)throw new Error("انتهت جلسة الدخول. أعد تحميل التطبيق.");
 const response=await fetch(edgeUrl,{method:"POST",headers:{Authorization:"Bearer "+token,apikey:SUPABASE_KEY,"Content-Type":"application/json"},body:JSON.stringify({action:"live",org_id:cloudOrg,mode:mode==="promo"?"speak":"conversation",question:mode==="promo"?question:"",sdp:livePc.localDescription.sdp})});
 if(!response.ok){let msg="فشل إنشاء جلسة الصوت.";try{msg=(await response.json()).error||msg}catch(_){}throw new Error(msg)}
 const contentType=response.headers.get("content-type")||"";
 let sdp="";
 if(contentType.includes("application/sdp"))sdp=await response.text();
 else {const liveResult=await response.json();sdp=liveResult?.transport?.sdp||liveResult?.sdp||"";}
 if(!sdp.startsWith("v=0"))throw new Error("لم يصل وصف اتصال الصوت الصحيح من محرك GPT-Live.");
 await livePc.setRemoteDescription({type:"answer",sdp});
 if(mode==="promo")status("اتصال الصوت جاهز. انتظر بدء التعليق ثم سجّل الفيديو لدمج الصوت داخله.");
 else status("المستشار الصناعي متصل صوتياً. تحدث بعد سماع نغمة الاتصال.");
}
async function disconnect(show=true){
 try{if(localRecognition){localRecognition.onend=null;localRecognition.stop();localRecognition=null}}catch(_){}
 try{if(liveRecorder&&liveRecorder.state==="recording")liveRecorder.stop()}catch(_){}
 if(liveChannel){try{liveChannel.close()}catch(_){}liveChannel=null}
 if(livePc){try{livePc.close()}catch(_){}livePc=null}
 if(liveMic){liveMic.getTracks().forEach(t=>t.stop());liveMic=null}
 if(liveAudioContext){try{await liveAudioContext.close()}catch(_){}liveAudioContext=null}
 liveRecordDestination=null;
 document.querySelectorAll("audio[data-connected]").forEach(x=>x.remove());
 setButtons(false);if(show)status("تم إنهاء الاتصال الصوتي.");
}
function startCombinedRecording(){
 const canvas=byId("e27-canvas");if(!canvas||!canvas.captureStream)throw new Error("لا يمكن تسجيل المشهد المتحرك في هذا المتصفح.");
 if(!liveRecordDestination)throw new Error("لم يصل مسار صوت الذكاء الاصطناعي بعد. انتظر حتى يبدأ التعليق الصوتي.");
 const video=canvas.captureStream(25),tracks=[...video.getVideoTracks(),...liveRecordDestination.stream.getAudioTracks()];
 const combined=new MediaStream(tracks),mime=["video/webm;codecs=vp9,opus","video/webm;codecs=vp8,opus","video/webm"].find(x=>MediaRecorder.isTypeSupported(x));
 liveChunks=[];liveRecorder=new MediaRecorder(combined,mime?{mimeType:mime}:undefined);
 liveRecorder.ondataavailable=e=>{if(e.data.size)liveChunks.push(e.data)};
 liveRecorder.onstop=()=>{
  const blob=new Blob(liveChunks,{type:liveRecorder.mimeType||"video/webm"}),url=URL.createObjectURL(blob),a=document.createElement("a");
  a.href=url;a.download="WDRVM-2027-promo-with-AI-audio.webm";a.click();setTimeout(()=>URL.revokeObjectURL(url),10000);
  combined.getTracks().forEach(t=>t.stop());status("تم تنزيل فيديو البرومو مع صوت الذكاء الاصطناعي مدمجاً داخله.");
  const b=byId("e27-record");if(b)b.textContent="⏺ تسجيل البرومو بالصوت";
 };
 liveRecorder.start(500);const b=byId("e27-record");if(b)b.textContent="⏹ إيقاف التسجيل وتنزيل الفيديو";
 status("التسجيل جارٍ: الصورة المتحركة وصوت AI داخل ملف فيديو واحد.");
}
async function promo(){
 await disconnect(false);
 if(!("speechSynthesis" in window)){status("قراءة الصوت غير مدعومة على هذا الجهاز.");return}
 const u=new SpeechSynthesisUtterance(promoScript);u.lang="ar-SA";u.rate=.9;u.pitch=1;
 u.onstart=()=>status("يُقرأ البرومو الآن بصوت عربي من الجهاز. لا يحتاج إلى مفتاح API.");
 u.onend=()=>status("انتهت قراءة البرومو. يمكنك إعادة تشغيله.");
 speechSynthesis.cancel();speechSynthesis.speak(u);
}
function startLocalVoiceChat(){
 const Recognition=window.SpeechRecognition||window.webkitSpeechRecognition;
 if(!Recognition)throw new Error("التعرف الصوتي غير مدعوم في هذا المتصفح. استخدم المستشار النصي وزر قراءة الإجابة.");
 const engine=window.WDRVMInternalEngine;
 if(!engine||typeof engine.analyze!=="function")throw new Error("العقل الصناعي الداخلي غير جاهز.");
 localRecognition=new Recognition();localRecognition.lang="ar-SA";localRecognition.continuous=false;localRecognition.interimResults=false;
 localRecognition.onresult=e=>{
  const question=(e.results?.[0]?.[0]?.transcript||"").trim();if(!question)return;
  const answer=engine.analyze(question);
  const area=byId("e27-answer");if(area)area.textContent="سؤالك: "+question+"\\n\\n"+answer+"\\n\\nالمحرك: العقل الصناعي الداخلي WDRVM.";
  if("speechSynthesis" in window){const u=new SpeechSynthesisUtterance(answer);u.lang="ar-SA";u.rate=.92;speechSynthesis.cancel();speechSynthesis.speak(u)}
  status("تم تحليل السؤال الصوتي داخلياً وقراءة الإجابة.");
 };
 localRecognition.onerror=e=>status("تعذر التقاط الصوت: "+e.error+". يمكنك استخدام حقل السؤال النصي.");
 localRecognition.onend=()=>{localRecognition=null;setButtons(false);};
 setButtons(true);status("المستشار الداخلي يستمع الآن. تحدث بالعربية…");localRecognition.start();
}
async function chat(){
 await disconnect(false);
 try{startLocalVoiceChat()}catch(e){status("تعذر تشغيل المحادثة الصوتية: "+e.message)}
}
function stopRecording(){if(liveRecorder&&liveRecorder.state==="recording")liveRecorder.stop()}
function install(){
 const sec=byId("e27-enterprise");if(!sec)return;
 const promoBox=byId("e27-canvas")?.parentElement;
 if(promoBox&&!byId("e27-live-chat")){
  const b=document.createElement("button");b.id="e27-live-chat";b.className="btn";b.textContent="🎧 محادثة صوتية مع المستشار الداخلي";b.onclick=chat;byId("e27-play").insertAdjacentElement("afterend",b);
 }
 const oldAnalyze=byId("e27-analyze");if(oldAnalyze)oldAnalyze.onclick=analyze;
 const oldPlay=byId("e27-play");if(oldPlay){oldPlay.textContent="🎙️ إنشاء برومو بصوت عربي";oldPlay.onclick=promo}
 const oldStop=byId("e27-stop");if(oldStop)oldStop.onclick=()=>disconnect(true);
 const oldRecord=byId("e27-record");if(oldRecord){oldRecord.textContent="⏺ تسجيل البرومو بالصوت";oldRecord.onclick=()=>{try{if(liveRecorder&&liveRecorder.state==="recording")stopRecording();else startCombinedRecording()}catch(e){status("خطأ: "+e.message)}}}
}
if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",()=>setTimeout(install,0));else setTimeout(install,0);
window.addEventListener("beforeunload",()=>{try{if(livePc)livePc.close();if(liveMic)liveMic.getTracks().forEach(t=>t.stop())}catch(_){}});
})();