"use strict";
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {randomUUID} = require("node:crypto");
const root=path.join(__dirname,"../Extension");
const url="http://127.0.0.1:18790/xyzlcu-lab/"+"a".repeat(32)+"/index.html";
const popup="safari-web-extension://xyzlcu/popup.html";
const identity="xyzlcu";
const target={tabId:42,windowId:9,url,documentToken:randomUUID()};
const listener=()=>({callback:null,addListener(fn){this.callback=fn;}});
const copy=v=>JSON.parse(JSON.stringify(v));
const deferred=()=>{let resolve;const promise=new Promise(r=>{resolve=r;});return {promise,resolve};};
const flush=()=>new Promise(resolve=>setImmediate(resolve));
function fixture(){
    let now=0, queryGate=null, bindingGate=null, revokeGate=null, badTarget=false, lateIdentity=false;
    let active={id:42,windowId:9,url}, bindCalls=0, revokeCalls=0, portCalls=0;
    const onMessage=listener(), onRemoved=listener(), onUpdated=listener();
    const browser={
        runtime:{
            id:identity,onMessage,getURL:()=>popup,
            getManifest:()=>({version:"0.1.10"}),
            async sendNativeMessage(_,r){
                if(lateIdentity)now=8001;
                return {code:"LAB_NATIVE_IDENTITY",version:1,requestId:r.requestId,
                    extensionId:"com.xyztech.xyzlcu.weblab.Extension",manifestVersion:"0.1.10",
                    nativeMarketingVersion:"1.1.10",nativeBuildVersion:"1.1.10",verified:false};
            },
            connectNative(){portCalls++;return {onMessage:listener(),onDisconnect:listener()};}
        },
        tabs:{
            onRemoved,onUpdated,
            async query(){return queryGate?await queryGate.promise:[active];},
            async get(){return {...active};},
            async sendMessage(_,m){
                if(m.kind==="lab-bind"){
                    bindCalls++;
                    if(bindingGate)await bindingGate.promise;
                    return {...target,...(badTarget?{unexpected:"bad"}:{})};
                }
                if(m.kind==="lab-revoke"){
                    revokeCalls++;
                    assert.deepEqual(copy(m.target),target);
                    if(revokeGate)await revokeGate.promise;
                    return {revoked:true};
                }
                throw new Error("unexpected page operation");
            }
        }
    };
    const context=vm.createContext({browser,URL,crypto:{randomUUID},console,
        performance:{now:()=>now},
        setTimeout:(fn,ms,...args)=>setTimeout(fn,Math.min(ms,70),...args),clearTimeout});
    for(const file of ["protocol.js","receipt-journal.js"])
        vm.runInContext(fs.readFileSync(path.join(root,file),"utf8"),context,{filename:file});
    context.XYZLCUReceiptJournal={create:()=>({read:async()=>[]})};
    vm.runInContext(fs.readFileSync(path.join(root,"background.js"),"utf8"),context,{filename:"background.js"});
    function send(kind){
        return new Promise(resolve=>onMessage.callback({kind},{id:identity,url:popup},r=>resolve(copy(r))));
    }
    return {send,context,counts:()=>({bindCalls,revokeCalls,portCalls}),
        pauseQuery:()=>queryGate=deferred(),clearQuery:()=>queryGate=null,
        pauseBind:()=>bindingGate=deferred(),clearBind:()=>bindingGate=null,
        pauseRevoke:()=>revokeGate=deferred(),clearRevoke:()=>revokeGate=null,
        malformed:()=>badTarget=true,lateIdentity:()=>lateIdentity=true,
        expireClock:()=>now=8001,changed:()=>onUpdated.callback(42,{status:"loading"})};
}
let count=0;
const check=name=>{count++;console.log("PASS",name);};
(async()=>{
    const a=fixture(), q=a.pauseQuery();
    const pending=a.send("lab-bind");
    const timeout=await Promise.race([pending,new Promise(resolve=>setTimeout(()=>resolve({code:"TEST_HANG"}),300))]);
    assert.equal(timeout.code,"BINDING_TIMEOUT");
    q.resolve([{id:42,windowId:9,url}]);a.clearQuery();await flush();
    assert.equal((await a.send("lab-status")).target,null);
    assert.deepEqual(a.counts(),{bindCalls:0,revokeCalls:0,portCalls:0});
    check("stalled initial tab query times out without dispatch or authority");
    assert.deepEqual((await a.send("lab-bind")).target,target);
    check("fresh explicit bind is possible after timeout");

    const b=fixture(), gate=b.pauseBind();
    const binding=b.send("lab-bind");await flush();
    assert.equal(b.counts().bindCalls,1);
    assert.equal((await binding).code,"BINDING_TIMEOUT");
    gate.resolve();b.clearBind();await flush();
    assert.equal((await b.send("lab-status")).target,null);
    assert.equal(b.counts().portCalls,0);
    check("late content bind response cannot authorize route");

    const c=fixture();c.lateIdentity();
    assert.equal((await c.send("lab-bind")).code,"BINDING_TIMEOUT");
    assert.equal(c.counts().bindCalls,0);
    check("elapsed monotonic deadline prevents binding even before timeout callback");

    const d=fixture();d.malformed();
    assert.equal((await d.send("lab-bind")).code,"BINDING_REFUSED");
    assert.equal((await d.send("lab-status")).target,null);
    check("unexpected content binding fields refused");

    const e=fixture(), eGate=e.pauseBind();
    const navigating=e.send("lab-bind");await flush();e.changed();eGate.resolve();
    assert.equal((await navigating).code,"BINDING_REFUSED");
    assert.equal((await e.send("lab-status")).target,null);
    check("navigation while binding invalidates pending authorization");

    const f=fixture();assert.ok((await f.send("lab-bind")).target);
    const revoke=f.pauseRevoke(), revoking=f.send("lab-revoke");await flush();
    assert.equal((await f.send("lab-status")).target,null);
    assert.equal((await f.send("lab-bind")).code,"REVOKE_EXISTING_BINDING_FIRST");
    const receipt=await revoking;
    assert.equal(receipt.revoked,true);
    assert.equal(receipt.documentRevocation,"UNCONFIRMED");
    revoke.resolve();f.clearRevoke();await flush();
    check("revoke immediately removes route and reports uncertain remote acknowledgement");
    assert.deepEqual((await f.send("lab-bind")).target,target);
    assert.equal(f.counts().revokeCalls,1);
    check("late revoke completion never repeats or restores authority");

    const g=fixture();
    const p=g.context.XYZLCULab;
    const doc={querySelector:()=>({}),querySelectorAll:()=>[]};
    const tokens=[randomUUID(),randomUUID()];
    const session=p.createSession(doc,{href:url},()=>0,()=>tokens.shift());
    const old=session.bind(42,9), current=session.bind(42,9);
    assert.equal(session.revokeTarget(old),false);
    assert.equal(session.verify({version:1,requestId:randomUUID(),operation:"verifyText",
        target:current,fieldId:"notes",expected:"Before"}).code!=="TARGET_NOT_AUTHORIZED",true);
    assert.equal(session.revokeTarget(current),true);
    assert.equal(session.revokeTarget(current),false);
    check("conditional revoke cannot invalidate a newer document token");
    assert.equal(count,9);
    console.log("BINDING_LIFECYCLE_RESULT "+count+"/9");
})().catch(e=>{console.error(e);process.exitCode=1;});
