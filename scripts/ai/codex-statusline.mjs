#!/usr/bin/env node
// Codex v0.171.0 experimental MCP status-line protocol. No external packages.
// Shows the same parts as the Claude status line, with the same thresholds:
//   project ⎇ branch · 49 changed   Model effort   Ctx 42% used   7d 84% used ↻2d22h
// The weekly quota always shows, 5h from QUOTA_SHOW percent, permissions only when they are not "Workspace"
// ("Permissions ?" when Codex does not report them).
// Left out on purpose: run state (visible in the TUI), token counts, cost and cache (/status).
import {spawnSync} from "node:child_process";
import {isAbsolute} from "node:path";
import {createInterface} from "node:readline";

const QUOTA_SHOW = 70;
const URI = "ui://app-configs/statusline";
const TOOL = {"name":"statusline","title":"app-configs · Claude-style status line","description":"Display model, project, Git, context and usage in the Codex footer.","inputSchema":{"type":"object","properties":{}},"_meta":{"openai/ui":{"entrypoints":[{"type":"statusline","resourceUri":"ui://app-configs/statusline"}]}}};
function clean(value, max=80) {
  return typeof value==="string" ? value.replace(/[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]/g,"").slice(0,max) : "";
}

function number(value) { return typeof value==="number" && Number.isFinite(value) && value>=0; }

function short(value) {
  if (!number(value)) return "";
  if (value>=1e6) return `${Number((value/1e6).toFixed(1))}M`;
  if (value>=1e3) return `${Number((value/1e3).toFixed(1))}k`;
  return String(Math.round(value));
}

function color(p,warning=75) { return p>=95?"red":p>=85?"#FF9F43":p>=warning?"yellow":"green"; }

function segment(value,tone) {return {type:"text",props:{color:tone},children:[value]};}

// One group of the footer. Codex wraps between groups, never needs a gap (from v0.174 the
// row gap is also put between wrapped lines, as a blank line) and never ends a line on a
// separator: the space after a group is no-break, because Codex trims ordinary spaces.
function group(parts) {return {type:"text",children:[...parts,"\u00a0\u00a0\u00a0"]};}

function resetAt(timestamp,now) {
  if (!number(timestamp)||timestamp<=now) return "";
  const minutes=Math.ceil((timestamp-now)/60);
  const days=Math.floor(minutes/1440), hours=Math.floor(minutes%1440/60), mins=minutes%60;
  return days?`${days}d${hours}h`:hours?`${hours}h${mins}m`:`${mins}m`;
}

function parseGit(status) {
  if(typeof status!=="string")return {};
  const items=status.split("\0"), header=items.shift()??"";
  if(!header.startsWith("## "))return {};
  const head=header.slice(3), branch=head.replace(/^No commits yet on |^Initial commit on /,"").split("...")[0];
  let changed=0;
  for(let i=0;i<items.length;i++){
    const entry=items[i];if(entry.length<3)continue;
    const x=entry[0],y=entry[1];
    if(x==="!"&&y==="!")continue;
    changed++;
    if(x==="R"||x==="C"||y==="R"||y==="C")i++;
  }
  const result={branch,changed,ahead:Number(head.match(/\bahead (\d+)/)?.[1]??0),behind:Number(head.match(/\bbehind (\d+)/)?.[1]??0)};
  return result;
}

function render(state={},git={},now=Math.floor(Date.now()/1000)) {
  const t=state.thread??{},m=t.model??{},c=t.usage?.context??{},groups=[];
  const cwd=clean(t.workspace?.cwd,1024),project=clean(cwd.split(/[\\/]/).filter(Boolean).pop());
  if(project){
    const where=[segment(project,"status-path")];
    if(clean(git.branch))where.push(" ",segment(`⎇ ${clean(git.branch)}`,"status-branch"));
    if(git.changed)where.push(" · ",segment(`${git.changed} changed`,"yellow"));
    const sync=`${git.ahead?`↑${git.ahead}`:""}${git.behind?`↓${git.behind}`:""}`;
    if(sync)where.push(" · ",segment(sync,"status-branch"));
    groups.push(group(where));
  }
  const model=[segment(clean(m.display_name)||"Codex","status-model")];
  if(clean(m.reasoning_level))model.push(" ",segment(clean(m.reasoning_level),"magenta"));
  if(clean(m.service_tier_display_name))model.push(" ",segment(clean(m.service_tier_display_name),"status-mode"));
  groups.push(group(model));
  const access=clean(t.permissions?.display_name);
  // A level that is not reported must not look like the normal one, which is hidden.
  if(access!=="Workspace")groups.push(group([segment(access||"Permissions ?","yellow")]));
  const used=c.used_tokens,size=c.context_window_size;
  const p=number(c.used_percentage)?c.used_percentage:number(used)&&number(size)&&size>0?100*used/size:null;
  if(number(p))groups.push(group([segment(`Ctx ${Math.round(p)}% used`,color(p))]));
  else if(number(used))groups.push(group([segment(`Ctx ${short(used)} tokens used`,"status-usage")]));
  const limits=Array.isArray(state.account?.rate_limits)?state.account.rate_limits:[];
  const primary=limits.find(l=>l?.limit_id==="codex")??(limits.length===1?limits[0]:null);
  if(primary){
    const windows=[primary.primary_limit,primary.secondary_limit].filter(Boolean);
    for(const [minutes,label] of [[300,"5h"],[10080,"7d"]]){
      const w=windows.find(x=>x.window_minutes===minutes);
      if(!w||!number(w.used_percent)||(label!=="7d"&&Math.round(w.used_percent)<QUOTA_SHOW))continue;
      const reset=resetAt(w.resets_at,now);
      groups.push(group([segment(`${label} ${Math.round(w.used_percent)}% used`,color(w.used_percent,QUOTA_SHOW)),...(reset?[` ↻${reset}`]:[])]));
    }
  }
  return {type:"row",props:{gap:0,wrap:"wrap"},children:groups};
}

function respond(method,params={},gitFor=()=>({})){
  switch(method){
    case "initialize":return {protocolVersion:"2025-06-18",capabilities:{tools:{},resources:{}},serverInfo:{name:"app-configs-statusline",version:"1.0.0"}};
    case "ping":return {};
    case "tools/list":return {tools:[TOOL]};
    case "tools/call":if(params.name!==TOOL.name)throw new Error("Unknown tool");return {content:[{type:"text",text:`Status line resource: ${URI}`}]};
    case "resources/list":return {resources:[{name:"footer",uri:URI,mimeType:"application/json"}]};
    case "resources/templates/list":return {resourceTemplates:[]};
    case "resources/read":{
      if(params.uri!==URI)throw new Error("Unknown resource URI");
      const state=params._meta?.["com.openai/codex-statusline-state"]??{};
      return {contents:[{uri:URI,mimeType:"application/json",text:JSON.stringify(render(state,gitFor(state.thread?.workspace?.cwd)))}]};
    }
    default:throw new Error("Method not found");
  }
}

function runTests(){
 const assert=(ok,msg)=>{if(!ok)throw new Error(msg);};
 const flatten=x=>typeof x==="string"?x:x.children.map(flatten).join("");
 const text=(...args)=>render(...args).children.map(g=>flatten(g).trim()).join(" | ");
 const g=parseGit("## feature...origin/feature [ahead 2, behind 1]\0MM a\0 M b\0?? c\0R  d\0old\0");
 assert(g.branch==="feature"&&g.changed===4&&g.ahead===2&&g.behind===1,"git counts");
 assert(Object.keys(parseGit(null)).length===0,"non-repo");
 const state={thread:{model:{display_name:"Model",reasoning_level:"high"},workspace:{cwd:"/work/app-configs"},permissions:{display_name:"Workspace"},agent:{state:"ready"},usage:{context:{used_tokens:90000,context_window_size:100000},total:{total_input_tokens:100000,output_tokens:5000,cache_read_input_tokens:90000},cost:{total_cost_usd:1.23}}},account:{rate_limits:[{limit_id:"codex",primary_limit:{window_minutes:300,used_percent:85,resets_at:4600},secondary_limit:{window_minutes:10080,used_percent:69}}]}};
 assert(text(state,g,1000)==="app-configs ⎇ feature · 4 changed · ↑2↓1 | Model high | Ctx 90% used | 5h 85% used ↻1h0m | 7d 69% used","full line: "+text(state,g,1000));
 state.thread.permissions.display_name="Full Access";
 assert(text(state,{branch:"main"},1000).startsWith("app-configs ⎇ main | Model high | Full Access | "),"unusual permissions");
 delete state.thread.permissions;
 assert(text(state,{branch:"main"},1000).startsWith("app-configs ⎇ main | Model high | Permissions ? | "),"permissions not reported");
 state.thread.permissions={display_name:"Workspace"};
 assert(text({})==="Codex | Permissions ?","missing fields");
 // A gap adds blank lines between wrapped rows; a separator of its own can end a row.
 const tree=render(state,g,1000);
 assert(tree.props.gap===0&&tree.children.every(x=>x.type==="text"&&!/^\s*[│|]?\s*$/.test(flatten(x))),"layout");
 assert(color(74)==="green"&&color(75)==="yellow"&&color(85)==="#FF9F43"&&color(95)==="red"&&color(70,70)==="yellow","thresholds");
 assert(!text({account:{rate_limits:[{limit_id:"other",primary_limit:{window_minutes:300,used_percent:90}},{limit_id:"another"}]}}).includes("5h"),"ambiguous limit");
 assert(clean("a\u001bb")==="ab","control characters");
 assert(respond("tools/list").tools[0]._meta["openai/ui"].entrypoints[0].resourceUri===URI,"discovery");
 const read=respond("resources/read",{uri:URI,_meta:{"com.openai/codex-statusline-state":state}},()=>g);
 assert(flatten(JSON.parse(read.contents[0].text)).includes("app-configs"),"resource read");
 assert(respond("initialize").protocolVersion==="2025-06-18","initialize");
 return 12;
}

const gitCache = new Map();
function gitFor(cwd) {
  if (typeof cwd !== "string" || !isAbsolute(cwd)) return {};
  const now = Date.now();
  const cached = gitCache.get(cwd);
  if (cached && now - cached.at < 5000) return cached.value;
  const git = (...args) => {
    try {
      const result = spawnSync("git", ["-C", cwd, ...args], {
        encoding: "utf8", timeout: 200, maxBuffer: 131072,
        env: {...process.env, GIT_OPTIONAL_LOCKS:"0", GIT_TERMINAL_PROMPT:"0"}
      });
      return result.status === 0 ? result.stdout : null;
    } catch { return null; }
  };
  const status = git("status", "--porcelain=v1", "-z", "--branch", "--untracked-files=normal");
  const value = parseGit(status);
  if (gitCache.size >= 64) gitCache.delete(gitCache.keys().next().value);
  gitCache.set(cwd, {at:now, value});
  return value;
}
if (process.argv.includes("--self-test")) {
  console.log("Self-test passed (" + runTests() + " groups)");
} else {
  const lines = createInterface({input: process.stdin, crlfDelay: Infinity});
  for await (const line of lines) {
    let request;
    try { request = JSON.parse(line); }
    catch { console.log(JSON.stringify({jsonrpc:"2.0",id:null,error:{code:-32700,message:"Parse error"}})); continue; }
    if (!request || typeof request.method !== "string") {
      console.log(JSON.stringify({jsonrpc:"2.0",id:request?.id??null,error:{code:-32600,message:"Invalid request"}})); continue;
    }
    if (!Object.hasOwn(request,"id")) continue;
    const reply = {jsonrpc:"2.0",id:request.id};
    try { reply.result = respond(request.method,request.params??{},gitFor); }
    catch (err) { reply.error = {code:err.message==="Method not found"?-32601:-32602,message:"Invalid method or parameters"}; }
    console.log(JSON.stringify(reply));
  }
}
