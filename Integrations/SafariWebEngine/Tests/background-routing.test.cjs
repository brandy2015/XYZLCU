"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {randomUUID} = require("node:crypto");
const root = path.join(__dirname,"../Extension");
const url = "http://127.0.0.1:18790/xyzlcu-lab/" + "a".repeat(32) + "/index.html";
const popup = "safari-web-extension://xyzlcu/popup.html";
const identity = "xyzlcu";
const target = {tabId:42,windowId:9,url,documentToken:randomUUID()};
const listener = () => ({callback:null,addListener(fn){this.callback=fn;}});
const popupMessage = listener(), removed = listener(), updated = listener();
let active = {id:42,windowId:9,url};
let live = {...active};
let pausedGet = null;
let pausedWrite = null;
let rejectWrite = false;
let pausedIdentity = null;
let ports = [], writes = [], reads = [], queryCount=0, identityCalls=0, identityMode="match";
let journalMode="normal", malformedReceipt=false, pausedPrepare=null;
let mirrorOptIn=false, mirrorMode="stored", mirrors=[], pausedMirror=null;
const persisted = new Map();
const copy = value=>JSON.parse(JSON.stringify(value));
async function journalTransaction(mode, edit) {
  if(journalMode==="read-failure" && mode==="readonly")throw new Error("read failure");
  const plan=edit([...persisted.values()].map(copy));
  if(plan.put && plan.put.receipt===null){
    if(journalMode==="prepare-failure")throw new Error("prepare failed");
    if(pausedPrepare)await pausedPrepare;
  }
  if(plan.put && plan.put.receipt!==null && journalMode==="complete-failure")throw new Error("completion failed");
  if(plan.remove!==undefined)persisted.delete(plan.remove);
  if(plan.put!==undefined)persisted.set(plan.put.requestId,copy(plan.put));
  return copy(plan.value);
}
const browser = {
  runtime: {
    id:identity,onMessage:popupMessage,getURL:()=>popup,
    getManifest:()=>({version:"0.1.10"}),
    async sendNativeMessage(name,request){
      assert.equal(name,"com.xyztech.xyzlcu.weblab");
      if(request.kind==="lab-receipt-publish"){
        assert.equal(request.version,1);
        assert.equal(request.manifestVersion,"0.1.10");
        assert.deepEqual(Object.keys(request).sort(),["kind","manifestVersion","record","version"]);
        assert.deepEqual(copy(request.record),persisted.get(request.record.requestId));
        assert.ok(request.record.receipt && request.record.completedAt!==null);
        mirrors.push(copy(request));
        if(pausedMirror)await pausedMirror;
        if(mirrorMode==="error")throw new Error("native publication uncertain");
        return {code:mirrorMode==="denial"?"MIRROR_CONFLICT":"MIRROR_STORED",
          version:1,requestId:mirrorMode==="stale"?randomUUID():request.record.requestId,
          contextId:request.record.contextId,stored:mirrorMode!=="denial",verified:false};
      }
      assert.equal(request.kind,"lab-identify");assert.equal(request.version,1);
      identityCalls++;
      if(pausedIdentity)await pausedIdentity;
      if(identityMode==="unavailable")throw new Error("native unavailable");
      return {code:"LAB_NATIVE_IDENTITY",version:1,requestId:identityMode==="stale"?randomUUID():request.requestId,
        extensionId:"com.xyztech.xyzlcu.weblab.Extension",
        manifestVersion:identityMode==="mismatch"?"0.1.0":"0.1.10",
        nativeMarketingVersion:"1.1.10",nativeBuildVersion:"1.1.10",receiptMirrorConfigured:mirrorOptIn,verified:false};
    },
    connectNative(name){
      assert.equal(name,"com.xyztech.xyzlcu.weblab");
      const port={onMessage:listener(),onDisconnect:listener()};
      ports.push(port);
      return port;
    }
  },
  tabs:{
    onRemoved:removed,onUpdated:updated,
    async query(){queryCount++;return [active];},
    async get(id){assert.equal(id,42);return pausedGet ? await pausedGet : live;},
    async sendMessage(id,message,options){
      assert.equal(id,42);assert.equal(options.frameId,0);
      if(message.kind==="lab-bind")return {...target};
      if(message.kind==="lab-revoke")return {revoked:true};
      if(message.kind==="lab-verify"){
        reads.push({id,request:message.request});
        return {version:1,requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true,changed:false,dispatched:false};
      }
      assert.equal(message.kind,"lab-replace");
      writes.push({id,request:message.request});
      if(pausedWrite)await pausedWrite;
      if(rejectWrite)throw new Error("delivery uncertain");
      return {version:1,requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true,changed:true,dispatched:true,
        ...(malformedReceipt?{extra:"invalid"}:{})};
    }
  }
};
function loadBackground(){
  // Speed up only the explicit transport timeout in the owned mock.
  const context=vm.createContext({browser,URL,console,crypto:{randomUUID},performance:require("node:perf_hooks").performance,
    setTimeout:(fn,ms,...args)=>setTimeout(fn,ms===15000||ms===2000?80:ms,...args),clearTimeout});
  for(const file of ["protocol.js","receipt-journal.js"])
    vm.runInContext(fs.readFileSync(path.join(root,file),"utf8"),context,{filename:file});
  const actual=context.XYZLCUReceiptJournal;
  context.XYZLCUReceiptJournal={create:id=>actual.create(id,journalTransaction)};
  vm.runInContext(fs.readFileSync(path.join(root,"background.js"),"utf8"),context,{filename:"background.js"});
}
loadBackground();
function send(kind,sender={id:identity,url:popup}){
  return new Promise((resolve,reject)=>{
    try{
      const accepted=popupMessage.callback({kind},sender,x=>resolve(copy(x)));
      if(accepted===false)resolve({ignored:true});
    }catch(e){reject(e);}
  });
}
const request = (overrides={})=>({version:1,requestId:randomUUID(),operation:"replaceText",
  target:{...target},fieldId:"notes",expected:"Before",value:"After",...overrides});
const native=(r,port=ports.at(-1))=>port.onMessage.callback({userInfo:{requestJSON:JSON.stringify(r)}});
const receipt=async()=> (await send("lab-status")).receipt;
let count=0;
function check(name){count++;console.log("PASS",name);}
(async()=>{
  assert.deepEqual(await send("lab-bind",{id:identity,url,tab:{id:42}}),{ignored:true});
  assert.equal(queryCount,0); check("content page cannot authorize binding");
  active={id:42,windowId:9,url:"https://example.com/"};
  assert.equal((await send("lab-bind")).code,"NOT_A_LAB_TAB");assert.equal(ports.length,0);
  check("nonlab origin refused");
  active={id:42,windowId:9,url};
  assert.equal((await send("lab-identify")).code,"NATIVE_IDENTITY_MATCH");
  assert.equal(ports.length,0);check("read-only version probe does not bind or open a port");
  identityMode="mismatch";
  assert.equal((await send("lab-bind")).code,"NATIVE_IDENTITY_MISMATCH");
  assert.equal(ports.length,0);assert.equal((await send("lab-status")).target,null);
  check("old native manifest cannot authorize a new binding");
  identityMode="stale";
  assert.equal((await send("lab-bind")).code,"NATIVE_IDENTITY_MISMATCH");
  assert.equal(ports.length,0);check("unmatched native identity nonce refused");
  identityMode="unavailable";
  assert.equal((await send("lab-bind")).code,"NATIVE_IDENTITY_UNAVAILABLE");
  assert.equal(ports.length,0);check("unavailable native identity refuses binding");
  identityMode="match";
  live={id:42,windowId:10,url};
  assert.equal((await send("lab-bind")).code,"TARGET_CHANGED");
  assert.equal(ports.length,0);check("changed target during identity check refuses binding");
  live={...active};
  let identityRelease;
  pausedIdentity=new Promise(resolve=>{identityRelease=resolve;});
  const pendingBind=send("lab-bind");
  await new Promise(resolve=>setImmediate(resolve));
  active={id:100,windowId:10,url:"https://example.com/"};
  identityRelease();await pendingBind.then(r=>assert.equal(r.code,"TARGET_CHANGED"));
  pausedIdentity=null;active={...live};
  check("tab switched during identity challenge cannot be bound");
  assert.equal((await send("lab-connect-diagnostic")).code,"PORT_OBJECT_CREATED");
  const diag=ports.at(-1);
  assert.equal((await send("lab-status")).target,null);
  assert.equal((await send("lab-status")).transportProbe,null);
  check("explicit diagnostic connection does not bind any tab");
  const probeId=randomUUID();
  await diag.onMessage.callback({name:"xyzlcu.lab.probe.v1",userInfo:{probeId}});
  assert.equal((await send("lab-status")).transportProbe.probeId,probeId);
  assert.equal((await send("lab-status")).receipt,null);
  assert.equal(writes.length,0);assert.equal(reads.length,0);
  check("native diagnostic nonce received without any page dispatch");
  await diag.onMessage.callback({name:"xyzlcu.lab.replace.v1",userInfo:{probeId:randomUUID()}});
  await diag.onMessage.callback({name:"xyzlcu.lab.probe.v1",userInfo:{probeId:randomUUID(),requestJSON:"bad"}});
  assert.equal((await send("lab-status")).transportProbe.probeId,probeId);
  check("wrong or mixed diagnostic envelope refused");
  const flatProbe=randomUUID();
  await diag.onMessage.callback({name:"xyzlcu.lab.probe.v1",probeId:flatProbe});
  assert.equal((await send("lab-status")).transportProbe.probeId,flatProbe);
  check("explicit flat diagnostic envelope received without page dispatch");
  diag.onDisconnect.callback();
  assert.equal((await send("lab-status")).transportProbe,null);
  await diag.onMessage.callback({userInfo:{probeId}});
  assert.equal((await send("lab-status")).transportProbe,null);
  check("disconnect clears diagnostic receipt and ignores stale port");
  const binding=await send("lab-bind");
  assert.deepEqual(binding.target,target);assert.equal(binding.nativeConnected,true);check("explicit lab document binding");
  assert.equal((await send("lab-bind")).code,"REVOKE_EXISTING_BINDING_FIRST");check("second binding refused");
  active={id:100,windowId:10,url:"https://example.com/"};
  const valid=request();
  await native(valid);
  assert.equal(writes.length,1);assert.deepEqual(copy(writes[0].request),valid);
  assert.equal((await receipt()).requestId,valid.requestId);check("native command routes only to pinned background tab");
  await ports.at(-1).onMessage.callback({name:"xyzlcu.lab.verify.v1",userInfo:{requestJSON:JSON.stringify(request())}});
  assert.equal((await receipt()).code,"INVALID_MESSAGE_NAME");assert.equal(writes.length,1);
  check("operation and native message name must agree");
  await ports.at(-1).onMessage.callback({requestJSON:JSON.stringify(request()),userInfo:{requestJSON:JSON.stringify(request())}});
  assert.equal(writes.length,1);check("ambiguous native message envelope refused");
  const verification = {...request(),operation:"verifyText"};
  delete verification.value;
  await native(verification);
  assert.equal(reads.length,1);assert.equal(writes.length,1);
  assert.deepEqual(copy(reads[0].request),verification);
  assert.equal((await receipt()).verified,true);check("independent verification routes without write");
  await native({...verification,requestId:randomUUID(),value:"not allowed"});
  assert.equal((await receipt()).code,"INVALID_REQUEST");assert.equal(reads.length,1);assert.equal(writes.length,1);
  check("verification containing mutation value refused");
  await native(request({target:{...target,documentToken:randomUUID()}}));
  assert.equal((await receipt()).code,"TARGET_NOT_AUTHORIZED");assert.equal(writes.length,1);check("wrong document token refused");
  await native(request({target:{...target,tabId:100}}));
  assert.equal((await receipt()).code,"TARGET_NOT_AUTHORIZED");assert.equal(writes.length,1);check("wrong tab refused");
  await native(request({operation:"submit"}));
  assert.equal((await receipt()).code,"INVALID_REQUEST");assert.equal(writes.length,1);check("unsupported operation refused");
  live={id:42,windowId:10,url};
  await native(request());
  assert.equal((await receipt()).code,"TARGET_CHANGED");assert.equal(writes.length,1);check("moved tab invalidates binding");
  live={id:42,windowId:9,url};active={...live};
  assert.ok((await send("lab-bind")).target);
  updated.callback(42,{status:"loading"});
  await native(request());assert.equal((await receipt()).code,"TARGET_NOT_AUTHORIZED");
  assert.equal(writes.length,1);check("navigation invalidates binding");
  assert.ok((await send("lab-bind")).target);
  const oldPort=ports.at(-1);
  oldPort.onDisconnect.callback();
  assert.equal((await send("lab-status")).nativeConnected,false);
  assert.equal((await send("lab-status")).target,null);
  await native(request(),oldPort);assert.equal(writes.length,1);check("disconnected native port refuses delivery");
  assert.ok((await send("lab-bind")).target);
  oldPort.onDisconnect.callback();
  assert.equal((await send("lab-status")).nativeConnected,true);check("stale disconnect cannot clear current port");
  let release;
  pausedGet=new Promise(resolve=>{release=resolve;});
  const pending=native(request());
  assert.equal((await send("lab-revoke")).revoked,true);
  release(live);await pending;pausedGet=null;
  assert.equal(writes.length,1);assert.equal((await receipt()).code,"TARGET_CHANGED");
  check("revocation during identity read prevents dispatch");
  assert.ok((await send("lab-bind")).target);
  removed.callback(42);await native(request());
  assert.equal((await receipt()).code,"TARGET_NOT_AUTHORIZED");assert.equal(writes.length,1);
  check("closed tab cannot receive command");
  assert.ok((await send("lab-bind")).target);
  let releaseWrite;
  pausedWrite=new Promise(resolve=>{releaseWrite=resolve;});
  const pendingWrite=native(request());
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal(writes.length,2);
  ports.at(-1).onDisconnect.callback();
  releaseWrite();await pendingWrite;pausedWrite=null;
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal((await receipt()).verified,false);
  check("late success after disconnect cannot verify dispatch");
  assert.ok((await send("lab-bind")).target);
  rejectWrite=true;
  await native(request());
  rejectWrite=false;
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal((await receipt()).dispatched,true);
  assert.equal((await receipt()).verified,false);
  assert.equal(writes.length,3);
  check("failed mutation transport reports uncertain attempted dispatch, without replay");
  assert.equal(count,31);
  // Fresh explicit binding after the previous uncertain transport. The
  // owned mock is not a retry; each request has a separate UUID.
  assert.ok((await send("lab-bind")).target);
  const initialStatus=await send("lab-status");
  const firstContext=initialStatus.contextId;
  const preparedBefore=writes.length;
  journalMode="prepare-failure";
  await native(request());
  assert.equal((await receipt()).code,"RECEIPT_JOURNAL_UNAVAILABLE");
  assert.equal(writes.length,preparedBefore);
  journalMode="normal";
  check("journal prepare failure refuses before content dispatch");

  let releasePrepare;
  pausedPrepare=new Promise(resolve=>{releasePrepare=resolve;});
  const changed=request();
  const duringPrepare=native(changed);
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal(writes.length,preparedBefore);
  assert.equal((await send("lab-status")).activeRequest.requestId,changed.requestId);
  assert.equal((await send("lab-revoke")).revoked,true);
  releasePrepare();await duringPrepare;pausedPrepare=null;
  assert.equal(writes.length,preparedBefore);
  assert.equal((await receipt()).code,"TARGET_CHANGED");
  const changedRow=persisted.get(changed.requestId);
  assert.equal(changedRow.receipt.dispatched,false);
  check("revocation during journal commit prevents dispatch and records denial");

  assert.ok((await send("lab-bind")).target);
  const malformed=request();
  malformedReceipt=true;
  await native(malformed);
  malformedReceipt=false;
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal((await receipt()).dispatched,true);
  assert.equal((await send("lab-status")).target,null);
  assert.equal(writes.length,preparedBefore+1);
  assert.equal(persisted.get(malformed.requestId).receipt.verified,false);
  assert.equal(Object.hasOwn(persisted.get(malformed.requestId).receipt,"extra"),false);
  check("matching UUID with malformed receipt is uncertain and cannot restore authority");

  assert.ok((await send("lab-bind")).target);
  const incomplete=request({expected:"PRIVATE_SYNTHETIC_BEFORE",value:"PRIVATE_SYNTHETIC_AFTER"});
  journalMode="complete-failure";
  await native(incomplete);
  journalMode="normal";
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal(writes.length,preparedBefore+2);
  const incompleteStatus=await send("lab-status");
  assert.equal(incompleteStatus.target,null);
  assert.equal(incompleteStatus.activeRequest,null);
  assert.equal(incompleteStatus.journal.records.find(r=>r.requestId===incomplete.requestId).phase,"outcome-uncertain");
  check("completion failure retains prepared metadata, never success or replay");

  assert.ok((await send("lab-bind")).target);
  const successful=request();
  await native(successful);
  const completed=await send("lab-status");
  assert.equal(completed.receipt.verified,true);
  assert.equal(completed.journal.records.find(r=>r.requestId===successful.requestId).phase,"completed");
  const raw=JSON.stringify([...persisted.values()]);
  for(const forbidden of ["PRIVATE_SYNTHETIC_BEFORE","PRIVATE_SYNTHETIC_AFTER",target.documentToken,url,"fieldId","tabId","windowId","expected","value"])
    assert.equal(raw.includes(forbidden),false,forbidden);
  check("completed receipt committed without request content or binding metadata");
  await native(successful);
  assert.equal((await receipt()).code,"REPLAY_REFUSED");
  assert.equal(writes.length,preparedBefore+3);
  check("retained request UUID rejected before another content dispatch");

  const terminatedPort=ports.at(-1);
  terminatedPort.onDisconnect.callback();
  loadBackground();
  const restarted=await send("lab-status");
  assert.notEqual(restarted.contextId,firstContext);
  assert.equal(restarted.target,null);
  assert.equal(restarted.nativeConnected,false);
  assert.equal(restarted.receipt,null);
  assert.equal(restarted.activeRequest,null);
  const recovered=restarted.journal.records.find(r=>r.requestId===successful.requestId);
  assert.equal(recovered.historical,true);
  assert.equal(recovered.receipt.verified,true);
  const unresolved=restarted.journal.records.find(r=>r.requestId===incomplete.requestId);
  assert.equal(unresolved.phase,"outcome-uncertain");
  assert.equal(unresolved.receipt,null);
  assert.equal(writes.length,preparedBefore+3);
  check("new background context recovers historical receipts and uncertainty but no binding");
  journalMode="read-failure";
  assert.equal((await send("lab-status")).journal.state,"UNAVAILABLE");
  journalMode="normal";
  check("failed journal read is unavailable, not an empty successful history");

  assert.ok((await send("lab-bind")).target);
  const late=request();
  let releaseLate;
  pausedWrite=new Promise(resolve=>{releaseLate=resolve;});
  const lateOperation=native(late);
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal(writes.length,preparedBefore+4);
  await lateOperation;
  assert.equal((await receipt()).code,"OUTCOME_UNCERTAIN");
  assert.equal((await send("lab-status")).target,null);
  const saved=copy(persisted.get(late.requestId));
  assert.equal(saved.receipt.dispatched,true);
  releaseLate();pausedWrite=null;
  await new Promise(resolve=>setImmediate(resolve));
  assert.deepEqual(persisted.get(late.requestId),saved);
  assert.equal(writes.length,preparedBefore+4);
  check("bounded content timeout records uncertainty; late reply cannot upgrade or replay it");
  assert.equal(count,40);
  assert.equal(mirrors.length,0);
  check("default native identity never publishes metadata to a disabled mirror");

  mirrorOptIn=true;
  assert.equal((await send("lab-bind")).nativeIdentity.receiptMirrorConfigured,true);
  const published=request({expected:"PRIVATE_MIRROR_BEFORE",value:"PRIVATE_MIRROR_AFTER"});
  await native(published);
  let status=await send("lab-status");
  assert.equal(mirrors.length,1);
  assert.deepEqual(status.receiptMirror,{code:"MIRROR_STORED",requestId:published.requestId,
      contextId:status.contextId,stored:true});
  assert.equal(status.receipt.verified,true);
  const exportJSON=JSON.stringify(mirrors[0]);
  for(const forbidden of ["PRIVATE_MIRROR_BEFORE","PRIVATE_MIRROR_AFTER",target.documentToken,url,"fieldId","tabId","windowId","expected","value"])
      assert.equal(exportJSON.includes(forbidden),false,forbidden);
  check("only committed terminal metadata is published and acknowledgement is correlated");
  await native(published);
  assert.equal((await receipt()).code,"REPLAY_REFUSED");
  assert.equal(mirrors.length,1);
  check("replayed UUID cannot publish again or dispatch again");

  mirrorMode="denial";
  const conflict=request();
  await native(conflict);
  status=await send("lab-status");
  assert.equal(status.receipt.verified,true);
  assert.equal(status.receiptMirror.code,"MIRROR_CONFLICT");
  assert.equal(status.receiptMirror.stored,false);
  check("native mirror conflict cannot overwrite or downgrade committed DOM receipt");

  mirrorMode="stale";
  await native(request());
  status=await send("lab-status");
  assert.equal(status.receiptMirror.code,"MIRROR_ACK_INVALID");
  assert.equal(status.receiptMirror.stored,null);
  assert.equal(status.receipt.verified,true);
  check("stale acknowledgement remains unknown rather than proof of non-storage");

  mirrorMode="stored";
  let releaseMirror;
  pausedMirror=new Promise(resolve=>{releaseMirror=resolve;});
  const mirrorTimeout=request();
  const pendingMirror=native(mirrorTimeout);
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal((await send("lab-status")).activeRequest.phase,"mirroring");
  await pendingMirror;
  status=await send("lab-status");
  assert.equal(status.receiptMirror.code,"MIRROR_ACK_UNAVAILABLE");
  assert.equal(status.receiptMirror.stored,null);
  assert.equal(status.receipt.verified,true);
  const timedMirror=copy(status.receiptMirror), publishCount=mirrors.length;
  releaseMirror();pausedMirror=null;
  await new Promise(resolve=>setImmediate(resolve));
  assert.deepEqual((await send("lab-status")).receiptMirror,timedMirror);
  assert.equal(mirrors.length,publishCount);
  check("bounded mirror timeout never replays or upgrades on late acknowledgement");

  journalMode="complete-failure";
  const fail=request();
  await native(fail);
  journalMode="normal";
  status=await send("lab-status");
  assert.equal(status.receipt.code,"OUTCOME_UNCERTAIN");
  assert.equal(status.receiptMirror,null);
  assert.equal(mirrors.length,publishCount);
  check("failed browser transaction cannot publish a terminal native receipt");

  loadBackground();
  status=await send("lab-status");
  assert.equal(status.target,null);
  assert.equal(status.receiptMirror,null);
  assert.equal(mirrors.length,publishCount);
  assert.ok(status.journal.records.some(r=>r.requestId===mirrorTimeout.requestId && r.phase==="completed"));
  check("new background context retains journal but never restores authority or auto-exports");
  assert.equal(count,48);
  console.log("BACKGROUND_ROUTING_RESULT",count+"/48");
})().catch(error=>{console.error(error);process.exitCode=1;});
