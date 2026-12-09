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
const browser = {
  runtime: {
    id:identity,onMessage:popupMessage,getURL:()=>popup,
    getManifest:()=>({version:"0.1.4"}),
    async sendNativeMessage(name,request){
      assert.equal(name,"com.xyztech.xyzlcu.weblab");
      assert.equal(request.kind,"lab-identify");assert.equal(request.version,1);
      identityCalls++;
      if(pausedIdentity)await pausedIdentity;
      if(identityMode==="unavailable")throw new Error("native unavailable");
      return {code:"LAB_NATIVE_IDENTITY",version:1,requestId:identityMode==="stale"?randomUUID():request.requestId,
        extensionId:"com.xyztech.xyzlcu.weblab.Extension",
        manifestVersion:identityMode==="mismatch"?"0.1.0":"0.1.4",
        nativeMarketingVersion:"1.1.4",nativeBuildVersion:"1.1.4",verified:false};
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
        return {requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true,changed:false,dispatched:false};
      }
      assert.equal(message.kind,"lab-replace");
      writes.push({id,request:message.request});
      if(pausedWrite)await pausedWrite;
      if(rejectWrite)throw new Error("delivery uncertain");
      return {requestId:message.request.requestId,code:"VERIFIED_DOM_VALUE",verified:true};
    }
  }
};
const context = vm.createContext({browser,URL,console,crypto:{randomUUID},setTimeout,clearTimeout});
for(const file of ["protocol.js","background.js"]){
  vm.runInContext(fs.readFileSync(path.join(root,file),"utf8"),context,{filename:file});
}
const copy = value=>JSON.parse(JSON.stringify(value));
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
  console.log("BACKGROUND_ROUTING_RESULT",count+"/31");
})().catch(error=>{console.error(error);process.exitCode=1;});
