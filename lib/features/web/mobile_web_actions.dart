import 'dart:convert';

/// Only structured arguments cross the model boundary. Node references are
/// revalidated in the same JS turn as the requested action.
String mobileWebScript(Map<String, Object?> input) =>
    '(() => {const arg = ${jsonEncode(input)};\n$_body})()';

const _surface = r'''
function* points(doc,node){
  const win=doc.defaultView;
  for(const r of node.getClientRects()){
    const l=Math.max(0,r.left),rgt=Math.min(win.innerWidth,r.right);
    const t=Math.max(0,r.top),b=Math.min(win.innerHeight,r.bottom);
    if(rgt<=l || b<=t) continue;
    for(const [u,v] of [[.5,.5],[.12,.5],[.88,.5],[.5,.12],[.5,.88],
                         [.12,.12],[.88,.12],[.12,.88],[.88,.88]])
      yield [l+(rgt-l)*u,t+(b-t)*v];
  }
}
function parentPoint(frame,x,y){
  if(!frame || !frame.offsetWidth || !frame.offsetHeight) return null;
  const rect=frame.getBoundingClientRect();
  x=rect.left+(frame.clientLeft+x)*rect.width/frame.offsetWidth;
  y=rect.top+(frame.clientTop+y)*rect.height/frame.offsetHeight;
  return frame.ownerDocument.elementFromPoint(x,y)===frame ? [x,y] : null;
}
function surfacePoint(doc,x,y){
  while(doc!==document){
    const frame=doc.defaultView.frameElement;
    const point=parentPoint(frame,x,y);
    if(!point) return null;
    [x,y]=point;
    doc=frame.ownerDocument;
  }
  return [x,y];
}
const hidden='[hidden],[inert],[aria-hidden="true"]';
function visible(el){
  if(el.closest(hidden) || !el.getClientRects().length) return false;
  if(el.checkVisibility && !el.checkVisibility({checkOpacity:true})) return false;
  return el.ownerDocument.defaultView.getComputedStyle(el).visibility==='visible';
}
// Match short action labels even when the page delegates clicks to a container.
const actionText=/^(?:(?:继续|重新|开始)(?:搜索|访问|浏览|阅读|查看|使用|播放|下载|登录|加载|体验|前往|留在|进入|在).{0,16}|(?:立即|直接|前往)?打开.{1,24}|(?:在|使用|用).{1,20}(?:中打开|打开|继续|浏览|搜索)|(?:留在|返回|切换至?)(?:当前)?(?:网页|浏览器|应用|客户端|App)(?:版|端)?|(?:open|continue|stay|search)\s+.{1,28})$/i;
function actionLabel(node){
  if(node.childElementCount>6 || node.textContent.length>80) return false;
  const text=node.innerText?.trim().replace(/\s+/g,' ');
  if(!text || /[。！？!?,，；;：:、]|(?:可以|即可|然后|以便|请先|需要)/.test(text)) return false;
  if(!actionText.test(text)) return false;
  const parts=Array.from(node.children,child=>child.innerText?.trim().replace(/\s+/g,' '));
  return !parts.includes(text) && parts.filter(part=>part && actionText.test(part)).length<2;
}
function activeDialog(doc){
  const win=doc.defaultView;
  const explicit='dialog[open],[role=dialog],[role=alertdialog],[aria-modal=true]';
  const known=explicit+',.layui-layer,.weui-dialog,.van-popup,.van-dialog,.el-message-box,.el-dialog,.ant-modal,.uni-popup';
  const candidates=new Set(doc.querySelectorAll(known+
    ',.popbox,.popBox,.pop-up,[class*="dialog" i],[class*="popup" i],[class*="modal" i]'));
  // A fixed edge bar can contain the same buttons as a dialog. Only infer an
  // unmarked layer when it covers the centre and is not anchored to one edge.
  const chrome='header,footer,nav,[role=banner],[role=toolbar],[role=navigation],[role=search]';
  let el=doc.elementFromPoint(win.innerWidth/2,win.innerHeight/2);
  for(;el && el!==doc.body;el=el.parentElement){
    if(win.getComputedStyle(el).position!=='fixed' || el.closest(chrome)) continue;
    const r=el.getBoundingClientRect();
    if(r.width<win.innerWidth*.4 || r.height<96) continue;
    const atTop=r.top<=8, atBottom=r.bottom>=win.innerHeight-8;
    if(atTop!==atBottom || (atTop && !el.previousElementSibling)) continue;
    if(el.querySelector('input[type=search],input[placeholder*="搜索"],input[placeholder*="search" i],[role=searchbox],[role=search]')) continue;
    if(el.querySelector('.close,[aria-label="关闭"]') ||
       /确定|确认|取消|关闭|知道了/.test(el.innerText) ||
       el.innerText?.split('\n').some(line=>actionText.test(line.trim()))) candidates.add(el);
  }
  let top=null,level=-Infinity;
  for(const node of candidates){
    if(node===doc.body || !visible(node)) continue;
    const style=win.getComputedStyle(node);
    if(!node.matches(known) && (!['fixed','absolute'].includes(style.position) ||
       !node.childElementCount || node.matches(chrome) ||
       /__btn|[-_](close|header|footer|toolbar|nav|trigger|search)/i.test(node.className))) continue;
    if(!Array.from(points(doc,node)).some(([x,y])=>node.contains(doc.elementFromPoint(x,y)))) continue;
    const z=Number(style.zIndex)||0;
    if(!top || (top.contains(node) && node.matches(explicit)) ||
       (!top.contains(node) && z>=level)){
      top=node;
      level=z;
    }
  }
  return top;
}
''';

const _body = _surface + _actions;

const _actions = r'''
const fail = error => ({error});
if (!/^https?:$/.test(location.protocol)) return fail('unsupported_page');
const clean = s => String(s || '').replace(/\s+/g,' ').trim().slice(0,120)
  .replace(/https?:\/\/\S+/gi,'[链接]');
const hash = s => {
  let h=2166136261;
  for(let i=0;i<s.length;i++) h=Math.imul(h^s.charCodeAt(i),16777619);
  return (h>>>0).toString(36);
};
const docs=[document], dialogs=[], items=[], lines=[], selected=[];
const controls='a,button,input,textarea,select,summary,[role=button],[role=link],[role=tab],[role=menuitem],[role=radio],[role=checkbox],[role=switch],[role=option],[role=combobox],[role=searchbox],[onclick],[data-href],[tabindex="0"]';
const dialogButtons='.btn,.close,.confirm,.cancel,[class*="-btn"],[class*="_btn"],[class*="close" i],[class*="confirm" i],[class*="cancel" i]';
function labelFor(n,dialog){
  const labelled=n.getAttribute('aria-labelledby')?.split(/\s+/).slice(0,6)
    .map(id=>n.ownerDocument.getElementById(id)?.textContent).join(' ').trim();
  return clean(n.getAttribute('aria-label')||labelled||n.labels?.[0]?.innerText||
    n.placeholder||n.title||n.alt||
    (n.matches('input[type=button],input[type=submit],input[type=reset]') && n.value)||
    (n.tagName==='SELECT'?'':n.innerText?.trim())||n.querySelector('img[alt]')?.alt||
    (dialog && n.matches('.close,[class*="close" i]')?'关闭':''));
}
const interactive = el => {
  if(!el || el.nodeType!==1) return false;
  if(el.matches(controls) || typeof el.onclick==='function') return true;
  // Vue attaches invokers to the element, React delegates to the root.
  for(const key of Object.keys(el)){
    if(key.startsWith('__reactProps$') && typeof el[key]?.onClick==='function') return true;
    if(key==='__vue__' && el[key]?.$vnode?.data?.on?.click) return true;
  }
  for(const key of Object.getOwnPropertySymbols(el)){
    if(key.description==='_vei' && el[key]?.onClick) return true;
  }
  return false;
};
const rowSelector='li,article,tr,[role=listitem],[role=row],ion-item,.van-cell,.weui-cell,.uni-list-item,.mui-table-view-cell,[class*="list-item"],[class*="listItem"],[class*="notice-item"],[class*="news-item"],[class*="noticeItem"]';
function outsideScrollArea(n,win){
  const r=n.getBoundingClientRect();
  if(!r.width || !r.height) return false;
  if(r.bottom<=0 || r.top>=win.innerHeight || r.right<=0 || r.left>=win.innerWidth) return true;
  for(let p=n.parentElement;p && p!==win.document.body;p=p.parentElement){
    const style=win.getComputedStyle(p);
    const vertical=/auto|scroll/.test(style.overflowY), horizontal=/auto|scroll/.test(style.overflowX);
    if(!vertical && !horizontal) continue;
    const box=p.getBoundingClientRect();
    if(vertical && (r.bottom<=box.top || r.top>=box.bottom) ||
       horizontal && (r.right<=box.left || r.left>=box.right)) return true;
  }
  return false;
}
// A result card may stretch its title link over a separate attribution link.
// Match only the actual topmost link, never a covered element underneath it.
function coveringLink(n,el){
  if(!n.matches('a[href]:not([download])') || !/^https?:$/.test(n.protocol)) return null;
  const link=el.closest('a[href]:not([download])');
  if(!link || link.href!==n.href || link.target!==n.target ||
     !visible(link) || link.closest('[aria-disabled=true],fieldset[disabled]')) return null;
  const row=n.closest('li,article,[role=listitem],[role=row]');
  return row && row===link.closest('li,article,[role=listitem],[role=row]') &&
    n.closest('dialog,[role=dialog],[role=alertdialog],[aria-modal=true]')===
    link.closest('dialog,[role=dialog],[role=alertdialog],[aria-modal=true]') ? link : null;
}
function hit(doc,n,action=false){
  const probes=action && arg.probe ? [] : null;
  for(const [x,y] of points(doc,n)){
    const el=doc.elementFromPoint(x,y);
    if(!el) continue;
    const anchor=n.contains(el) ? n : coveringLink(n,el);
    if(!anchor) continue;
    const point=surfacePoint(doc,x,y);
    if(!point) continue;
    let nested=false;
    for(let p=el;p && p!==anchor;p=p.parentElement){
      if(interactive(p) || p.matches('[contenteditable=true]')){nested=true;break;}
    }
    if(nested) continue;
    if(probes){
      probes.push(point);
      if(probes.length===9) break;
    }else if(!action || !arg.point || point.every((v,i)=>v===arg.point[i])){
      return {el:anchor===n ? el : anchor};
    }
  }
  return probes?.length ? {probes} : null;
}
const watchKey=Symbol.for('huazhu.mobile.readWatch');
const quietMs=220, sparseMs=1600;
// The same WebView can keep the document alive across in-page navigations.
// Expire the observer even if the calling action is cancelled mid-read.
function readDelay(doc,scope,dialog){
  if(!scope || doc.readyState!=='complete') return 160;
  const route=hash(doc.location.href);
  let state=doc[watchKey];
  if(!state || state.scope!==scope || state.route!==route){
    if(state){
      clearTimeout(state.timer);
      state.observer.disconnect();
    }
    state={scope,route,changed:performance.now()};
    const changed=()=>{
      state.changed=performance.now();
      state.sparse=undefined;
    };
    state.observer=new MutationObserver(changed);
    state.observer.observe(scope,{subtree:true,childList:true,characterData:true,
      attributes:true,attributeFilter:['class','hidden','aria-hidden','aria-busy','open','href','disabled','aria-disabled','src']});
    doc[watchKey]=state;
    state.timer=setTimeout(()=>{
      state.observer.disconnect();
      if(doc[watchKey]===state) delete doc[watchKey];
    },6500);
  }
  const busy=doc.querySelectorAll('[aria-busy="true"],[role="progressbar"],.loading,.spinner');
  for(let i=0;i<Math.min(busy.length,20);i++){
    if(!visible(busy[i]))continue;
    state.changed=performance.now();
    state.sparse=undefined;
    return 240;
  }
  const quiet=performance.now()-state.changed;
  if(quiet<quietMs) return Math.ceil(quietMs-quiet);
  if(state.sparse===undefined){
    const text=(scope.innerText||'').trim();
    if(text && /^(?:加载中|正在加载|请稍候|请稍等|loading)?[.…。\s]*$/i.test(text)) return 240;
    // A hidden form must not make a single visible link look like a full view.
    let count=0;
    if(text.length<160){
      for(const el of scope.querySelectorAll(controls)){
        if(!el.matches('input[type=hidden],input[type=password],input[type=file]') &&
           visible(el) && ++count===2)break;
      }
    }
    if(!text && !count && !scope.querySelector('iframe,img,canvas'))return 240;
    state.sparse=!!dialog || (text.length<160 && count<2);
  }
  return state.sparse ? Math.max(0,Math.ceil(sparseMs-quiet)) : 0;
}
let chars=0, blockedFrames=0, limited=false, dialogInfo=null;
const refKey=Symbol.for('huazhu.mobile.controlRefs');
const offset=arg.offset||0;
const settling=arg.android && arg.op==='read';
const acting=arg.op==='click'||arg.op==='fill';
const targeted=acting || arg.op==='scroll';
const targetFrame=acting ? Number(arg.ref?.split('.')[0]) : Number(arg.frame||0);
if(targeted && (!Number.isInteger(targetFrame) || targetFrame<0 || targetFrame>=64))
  return fail('stale_element');
let retryAfter=0;
if(settling && document.readyState!=='complete')
  return {pending:true,readyState:document.readyState};
if(settling){
  const last=document[watchKey];
  if(last?.sparse && last.scope.isConnected && last.route===hash(location.href)){
    const remaining=sparseMs-(performance.now()-last.changed);
    if(remaining>0)return {pending:true,readyState:document.readyState,retryAfter:Math.ceil(remaining)};
  }
}
// Assign the same breadth-first indexes as a read, stopping at the requested document.
for(const [index,doc] of docs.entries()){
  if(targeted && docs.length>targetFrame && index!==targetFrame) continue;
  const dialog=activeDialog(doc);
  dialogs[index]=dialog;
  if(targeted && index===targetFrame) break;
  if(settling) retryAfter=Math.max(retryAfter,readDelay(doc,dialog||doc.body,dialog));
  for(const frame of (dialog||doc).querySelectorAll('iframe')){
    if(docs.length<64 && frame.contentDocument && visible(frame) && hit(doc,frame))
      docs.push(frame.contentDocument);
    else blockedFrames++;
    if(targeted && docs.length>targetFrame) break;
  }
}
if(retryAfter) return {pending:true,readyState:document.readyState,retryAfter};
// A child dialog must not fall behind the parent's first page of controls.
if(targeted && !docs[targetFrame])return fail('stale_element');
const order=targeted ? [targetFrame] :
  docs.map((_,i)=>i).sort((a,b)=>Number(!!dialogs[b])-Number(!!dialogs[a]));
for(const d of order){
  const doc=docs[d], win=doc.defaultView, dialog=dialogs[d];
  if(!doc.body || !win) continue;
  const scope=dialog||doc.body;
  const version=hash(win.location.href+'|'+win.performance.timeOrigin);
  // Keep references tied to live nodes when a framework inserts or replaces siblings.
  const refs=doc[refKey]??(doc[refKey]={nodes:new WeakMap(),next:0});
  if(!refs.nodes.has(scope)) refs.nodes.set(scope,refs.next++);
  const prefix=d+'.'+refs.nodes.get(scope)+'.';
  if(arg.ref && Number(arg.ref.split('.')[0])===d && !arg.ref.startsWith(prefix))
    return fail(dialog?'dialog_changed':'stale_element');
  if(dialog && arg.op==='read' && !dialogInfo){
    const heading=dialog.querySelector('h1,h2,h3,[role=heading],.title,.layui-layer-title');
    const title=dialog.matches('[aria-label],[aria-labelledby]') ? labelFor(dialog,false) : clean(heading?.innerText||dialog.title);
    dialogInfo={frame:d,title:title.slice(0,80)};
  }
  if(arg.op==='scroll' && d===(arg.frame||0)){
    const root=dialog||doc.scrollingElement;
    const horizontal=arg.direction==='left'||arg.direction==='right';
    const canScroll=el=>horizontal ? el.scrollWidth>el.clientWidth+2 : el.scrollHeight>el.clientHeight+2;
    const sign=['up','left'].includes(arg.direction)?-1:1;
    const prop=horizontal?'scrollLeft':'scrollTop';
    const candidates=new Set();
    for(const [x,y] of [[.5,.52],[.5,.75],[.25,.45],[.75,.45]]){
      let el=doc.elementFromPoint(win.innerWidth*x,win.innerHeight*y);
      while(el && el!==doc.body && scope.contains(el)){
        const style=win.getComputedStyle(el);
        if(canScroll(el) && /auto|scroll/.test(horizontal?style.overflowX:style.overflowY)){
          candidates.add(el);
        }
        el=el.parentElement;
      }
    }
    function* scrollTargets(){
      yield* candidates;
      if(dialog){
        const walk=doc.createTreeWalker(dialog,NodeFilter.SHOW_ELEMENT);
        for(let el=walk.nextNode();el;el=walk.nextNode()){
          if(!candidates.has(el) && canScroll(el) &&
             /auto|scroll/.test(win.getComputedStyle(el)[horizontal?'overflowX':'overflowY']) && hit(doc,el))
            yield el;
        }
      }
      if(root && !candidates.has(root)) yield root;
    }
    for(const target of scrollTargets()){
      if(!canScroll(target)) continue;
      const before=target[prop];
      const amount=sign*Math.round((horizontal?target.clientWidth:target.clientHeight)*.8);
      target.scrollBy({[horizontal?'left':'top']:amount,behavior:'instant'});
      if(target[prop]!==before) return {moved:true,position:target[prop]};
    }
    return {moved:false,position:root?.[prop]||0};
  }
  const excluded=hidden+',script,style,noscript,template,option,[contenteditable=true],input[type=hidden],input[type=password]';
  // Row and delegated-click inference depends on ancestors. Revisit the same
  // path and revalidate the live node, including its label, scope and hit test.
  const targetId=acting ? Number(arg.ref?.split('.')[2]) : -1;
  const saved=acting && refs.targets?.get(targetId);
  const path=[];
  if(saved){
    const target=saved.deref();
    if(!target?.isConnected || !scope.contains(target) || refs.nodes.get(target)!==targetId)
      return fail('stale_element');
    for(let el=target;el!==scope;el=el.parentElement){
      if(!el || el.matches(excluded))return fail('stale_element');
      path.push(el);
    }
  }
  const walk=saved ? null : doc.createTreeWalker(scope,NodeFilter.SHOW_ELEMENT|NodeFilter.SHOW_TEXT,{
    acceptNode(n){
      if(n.nodeType===1 && n.matches(excluded))return NodeFilter.FILTER_REJECT;
      return NodeFilter.FILTER_ACCEPT;
    }
  });
  let n; const rows=new WeakSet(),delegates=new WeakSet();
  while(n=saved ? path.pop() : walk.nextNode()){
    if(limited && chars>=2200)break;
    if(n.nodeType===3){
      if(arg.op!=='read' || chars>=2200 || !n.data.slice(0,512).trim()) continue;
      const p=n.parentElement;
      if(!p || p.tagName==='TEXTAREA' || !visible(p)) continue;
      const rect=p.getBoundingClientRect();
      if(rect.bottom<0 || rect.top>win.innerHeight || rect.right<0 || rect.left>win.innerWidth) continue;
      const line=n.data.slice(0,2200-chars).replace(/\s+/g,' ').trim().replace(/https?:\/\/\S+/gi,'[链接]');
      if(line){lines.push(line);chars+=line.length;}
      continue;
    }
    if(n.tagName==='IFRAME') continue;
    if(arg.op==='read' && limited) continue;
    let inferred=false,dialogButton=false;
    if(interactive(n)){
      if(n.matches('div,section,span,footer,aside') && n.childElementCount>1 &&
         n.childElementCount<=12 && Array.from(n.children).filter(actionLabel).length>1){
        delegates.add(n);
        continue;
      }
    }else{
      const plain=n instanceof win.HTMLElement && actionLabel(n);
      if(!plain && !n.matches('div,span,label,section,p,h2,h3,h4,dt,dd,i,b,strong,'+rowSelector)) continue;
      const container=n.closest(controls);
      if((container && container!==scope && !delegates.has(container)) || n.querySelector(controls)) continue;
      dialogButton=plain || (dialog && !n.querySelector(dialogButtons) && (n.matches(dialogButtons) ||
        /^(确定|确认|取消|关闭|知道了|我知道了|稍后|继续|同意|拒绝|返回|×|✕|OK|Cancel)$/i.test(n.innerText?.trim())));
      const parent=n.parentElement;
      if(parent && rows.has(parent)){rows.add(n);continue;}
      const pointer=win.getComputedStyle(n).cursor==='pointer' &&
          (!parent || win.getComputedStyle(parent).cursor!=='pointer');
      if(!pointer && !dialogButton){
        const row=n.matches(rowSelector);
        const repeated=[n.previousElementSibling,n.nextElementSibling]
          .some(el=>el && el.localName===n.localName &&
            (n.classList.length ? el.classList.contains(n.classList[0]) : el.childElementCount===n.childElementCount));
        if(!row && !repeated && !n.matches('[class*=item i],[class*=row i],[class*=notice i]')) continue;
        const text=n.innerText?.trim()||'';
        if(!text || text.length>420 || n.querySelector(rowSelector) ||
           (!row && (text.match(/\d{4}[-./年]\d{1,2}[-./月]\d{1,2}/g)||[]).length!==1)) continue;
        inferred=true;
      }
    }
    if(n.matches(controls) || inferred || dialogButton || n.matches(rowSelector)) rows.add(n);
    if(saved && path.length)continue;
    if(n.disabled || n.closest('[aria-disabled=true],fieldset[disabled]') || !visible(n)) continue;
    const offscreen=arg.op==='read' && !hit(doc,n);
    if(offscreen && !outsideScrollArea(n,win)) continue;
    const label=labelFor(n,dialog);
    const type=inferred?'row':dialogButton?'button':n.type||n.getAttribute('role')||n.localName;
    if(n.matches('input,textarea,select') && (/file|password|hidden/i.test(type) ||
      /password|验证码|密码|口令|短信码|otp|one-time|cc-|token|cvv|pin码/i.test([label,n.name,n.id,n.autocomplete].join(' ')))) continue;
    if(!refs.nodes.has(n)){
      if(arg.op!=='read') continue;
      refs.nodes.set(n,refs.next++);
    }
    const ref=prefix+refs.nodes.get(n)+'.'+hash([version,type,label,n.id,n.name,n.href,n.form?.action,
      n.dataset?.id,n.dataset?.href,n.getAttribute('data-key'),n.getAttribute('onclick'),
      n.matches('input,select,textarea')?'':n.textContent.slice(0,512)].join('|'));
    if(arg.op==='read'){
      if(typeof WeakRef==='function' && items.length>=offset && items.length<offset+20){
        const targets=refs.targets??(refs.targets=new Map());
        const id=refs.nodes.get(n);
        targets.delete(id);
        targets.set(id,new WeakRef(n));
        if(targets.size>256)targets.delete(targets.keys().next().value);
      }
      const item={ref,type,label};
      if(offscreen) item.offscreen=true;
      if(inferred) item.verifyAfterClick=true;
      if(n.closest('[aria-selected=true],[aria-current=page],.active,.selected,.current,.cur,.on,.focus,.checked')){
        item.active=true;
        if(label && selected.length<12) selected.push({frame:d,label});
      }
      if(n.matches('input[type=checkbox],input[type=radio]')) item.checked=n.checked;
      else if(n.hasAttribute('aria-checked')) item.checked=n.getAttribute('aria-checked')==='true';
      if(n.tagName==='SELECT' && items.length>=offset){
        item.options=Array.prototype.slice.call(n.options,0,6).map(o=>clean(o.label).slice(0,36));
        item.selected=clean(n.selectedOptions[0]?.label);
      }
      items.push(item);
      if(items.length>offset+20) limited=true;
      continue;
    }
    if(ref!==arg.ref) continue;
    let target=hit(doc,n,true);
    if(!target && !arg.point){
      n.scrollIntoView({block:'center',inline:'nearest',behavior:'instant'});
      target=hit(doc,n,true);
    }
    if(!n.isConnected) return fail('stale_element');
    if(!target) return fail('obscured');
    if(arg.probe) return target;
    if(acting && doc[watchKey]){
      doc[watchKey].changed=performance.now();
      doc[watchKey].sparse=undefined;
    }
    if(arg.op==='click'){
      if(n.matches('a[href]') && !/^(https?|javascript):$/.test(n.protocol)) return fail('unsupported_link');
      const clickable=target.el instanceof win.HTMLElement ? target.el : n;
      const toggle=n.matches('input[type=checkbox],input[type=radio]') ? n :
        n.matches('summary') && n.parentElement?.localName==='details' ? n.parentElement : null;
      const local=toggle && doc.readyState==='complete' && !n.onclick && !n.onchange &&
        !clickable.closest('a,button,[onclick],[onchange],[formtarget],[data-href],[role=link]');
      const prop=toggle===n ? 'checked' : 'open';
      const before=local && toggle[prop], url=local && win.location.href;
      clickable.click();
      if(local && n.isConnected && n.ownerDocument===doc && toggle.isConnected &&
         doc.readyState==='complete' && win.location.href===url && toggle[prop]===!before)
        return {dispatched:true,label,localChange:true};
    }else if(arg.op==='fill'){
      if(n.readOnly || !n.matches('input,textarea,select') ||
         !['text','search','email','tel','number','url','textarea','select-one'].includes(type)) return fail('not_editable');
      if(type==='select-one'){
        const option=Array.prototype.find.call(n.options,o=>!o.disabled && (o.label===arg.value||o.value===arg.value));
        if(!option) return fail('option_missing');
        n.value=option.value;
      }else{
        const proto=type==='textarea'?win.HTMLTextAreaElement.prototype:win.HTMLInputElement.prototype;
        Object.getOwnPropertyDescriptor(proto,'value').set.call(n,arg.value);
      }
      for(const event of ['input','change']) n.dispatchEvent(new win.Event(event,{bubbles:true}));
    }else return fail('unsupported_action');
    return {dispatched:true,label};
  }

}
if(arg.op!=='read') return fail('stale_element');
const pending=!settling && (document.readyState!=='complete'||Array.from(document.querySelectorAll(
  '[aria-busy="true"],[role="progressbar"],.loading,.spinner')).slice(0,20).some(visible));
return {pending,readyState:document.readyState,...(settling?{settled:true}:{}),...(dialogInfo?{dialog:dialogInfo}:{}),selected,text:lines.join('\n'),items:items.slice(offset,offset+20),
  nextOffset:items.length>offset+20?offset+20:null,limited,blockedFrames,frames:docs.length};
''';

String mobileFrameListener(String token) =>
    '''
(() => {
  if(window === top || location.protocol !== 'https:' ||
     !location.hostname.endsWith('.chaoxing.com')) return;
  const key = ${jsonEncode(token)};
  window.addEventListener('message', event => {
    if(event.source !== parent || event.data !== 'hz:frame:1' ||
       !event.ports[0] || !event.origin.startsWith('https://') ||
       !event.origin.endsWith('.chaoxing.com')) return;
    const port = event.ports[0];
    const run=arg=>{$_body};
    let pending;
    port.onmessage = ({data}) => {
      if(!data || data.key !== key) return;
      if(pending){
        port.postMessage(data.point ? run({...pending,point:data.point}) : {error:'obscured'});
      }else{
        const arg=data.arg;
        const probe=arg.op==='click' || arg.op==='fill';
        const output=run({...arg,probe});
        if(probe && output.probes){
          pending=arg;
          port.postMessage(output);
          return;
        }
        port.postMessage(output);
      }
      port.close();
    };
    port.postMessage({ready:key});
  });
})();
''';

String mobileFrameCall(Map<String, Object?> args, String token) =>
    '''
const arg=${jsonEncode(args)}, key=${jsonEncode(token)};
$_surface
const local=()=>{$_actions};
const id=Number(arg.ref?.split('.')[0] || arg.frame || 0);
if(!Number.isInteger(id) || id<0)return {error:'stale_element'};
if(location.protocol!=='https:' || !location.hostname.endsWith('.chaoxing.com') ||
   (arg.op!=='read' && id<100))return local();
const output=id<100 ? local() : null;
if(output && !output.items)return output;
const frames=Array.from(document.querySelectorAll('iframe')).filter(f=>f.contentWindow &&
  !f.contentDocument && visible(f));
function reachable(frame,dialog=activeDialog(document)){
  return frame.isConnected && (!dialog || dialog.contains(frame)) &&
    Array.from(points(document,frame)).some(([x,y])=>document.elementFromPoint(x,y)===frame);
}
async function connect(frame,dialog) {
  if(!reachable(frame,dialog))return {error:'obscured'};
  const pair=new MessageChannel(), port=pair.port1;
  return new Promise(resolve=>{
    const finish=data=>{clearTimeout(timer);port.close();resolve(data);};
    const timer=setTimeout(()=>finish(null),1200);
    let connected=false;
    port.onmessage=({data})=>{
      if(!connected){
        if(data?.ready!==key)return finish(null);
        connected=true;
        const child={...arg,frame:0};
        if(arg.ref) child.ref=arg.ref.split('.').slice(1).join('.');
        port.postMessage({key,arg:child});
      }else if(data?.probes){
        // The child cannot see a parent overlay. Confirm the exact hit before dispatch.
        const point=reachable(frame) && data.probes.find(p=>parentPoint(frame,...p));
        port.postMessage({key,point});
      }else finish(data);
    };
    frame.contentWindow.postMessage('hz:frame:1','*',[pair.port2]);
  });
}
if(id>=100){
  const f=frames[id-100];
  if(!f)return {error:'stale_element'};
  const result=await connect(f);
  if(!result)return {error:'frame_unavailable'};
  if(result.items) for(const item of result.items)item.ref=id+'.'+item.ref;
  return result;
}
if(!frames.length)return output;
const dialog=activeDialog(document);
const responses=await Promise.all(frames.slice(0,12).map(frame=>connect(frame,dialog)));
if(arg.android && responses.some(data=>data?.pending))
  return {pending:true,readyState:document.readyState,
    retryAfter:Math.max(160,...responses.map(data=>Number(data?.retryAfter)||0))};
output.children=[];
for(const [i,data] of responses.entries()){
  if(!data?.items)continue;
  const frame=i+100;
  for(const item of data.items)item.ref=frame+'.'+item.ref;
  output.children.push({frame,text:data.text,items:data.items,selected:data.selected,
    dialog:data.dialog,nextOffset:data.nextOffset});
  output.blockedFrames=Math.max(0,output.blockedFrames-1);
}
return output;
''';

const mobileSameTabLinks = r'''
(() => {
  if (window !== window.top || window.__hzSameTab) return;
  window.__hzSameTab = true;
  window.addEventListener('click', event => {
    if (event.defaultPrevented || event.button !== 0 || event.ctrlKey ||
        event.metaKey || event.shiftKey || event.altKey) return;
    const link = event.target.closest?.('a[target="_blank" i][href]');
    if (!link || link.hasAttribute('download') || link.hasAttribute('onclick') ||
        !/^https?:$/.test(link.protocol) || link.origin !== location.origin ||
        document.querySelector('form textarea, input[type=radio], [contenteditable=true]') ||
        /exam|testpaper|answer|考试|试卷|作答/i.test(location.pathname+document.title+link.pathname+link.textContent)) return;
    const target = link.target;
    link.target = '_self';
    setTimeout(() => { if (link.target === '_self') link.target = target; }, 0);
  });
})();
''';
