import test from "node:test";
import assert from "node:assert/strict";
import {
  handleVisualAgent,
  validateAction,
  SYSTEM_INSTRUCTION,
} from "../functions/_shared/customer_visual_agent.ts";
const payload = {
  run_id: "00000000-0000-4000-8000-000000000001",
  step: 1,
  goal: "Find plumbing",
  locale: "en",
  screen: "explore",
  local_choices: false,
  image: "/9j/AAAA",
  targets: [
    { label: "Search", capability: "input", bounds: [100, 100, 900, 200] },
  ],
  history: [],
};
function fixture({
  auth = 200,
  budget = 200,
  reply = {
    action: "click",
    rationale: "Open search.",
    target_x: 500,
    target_y: 150,
  },
  upstream = 200,
} = {}) {
  const calls = [];
  return {
    calls,
    sleep: async () => {},
    env: (n) =>
      ({
        SUPABASE_URL: "https://fixture.invalid",
        SUPABASE_ANON_KEY: "anon",
        GEMINI_API_KEY: "secret-fixture",
        GEMINI_AGENT_MODEL: "gemini-3.6-flash",
      })[n],
    fetch: async (url, init) => {
      calls.push({ url, init });
      if (url.endsWith("/auth/v1/user"))
        return Response.json({ id: "customer" }, { status: auth });
      if (url.includes("/rpc/"))
        return Response.json(budget === 403 ? { code: "42501" } : {}, {
          status: budget,
        });
      if (upstream !== 200)
        return new Response("secret-fixture", { status: upstream });
      return Response.json({
        candidates: [
          {
            finishReason: "STOP",
            content: { parts: [{ text: JSON.stringify(reply) }] },
          },
        ],
      });
    },
  };
}
const request = (data = payload, token = true) =>
  new Request("https://fixture.invalid/agent", {
    method: "POST",
    headers: token ? { Authorization: "Bearer customer-jwt" } : {},
    body: JSON.stringify(data),
  });
test("authenticated screenshot request uses server key and brief JSON action", async () => {
  const d = fixture();
  const r = await handleVisualAgent(request(), d);
  assert.equal(r.status, 200);
  assert.equal((await r.json()).action, "click");
  assert.equal(d.calls.length, 3);
  const model = d.calls[2];
  assert.equal(model.init.headers["x-goog-api-key"], "secret-fixture");
  assert.equal(model.init.headers.Authorization, undefined);
  const b = JSON.parse(model.init.body);
  assert.equal(b.contents[0].parts[1].inlineData.mimeType, "image/jpeg");
  assert.match(SYSTEM_INSTRUCTION, /NOT private chain-of-thought/);
});
test("missing auth, denied role and quota prevent model requests", async () => {
  for (const [d, r, status] of [
    [fixture(), request(payload, false), 401],
    [fixture({ auth: 401 }), request(), 401],
    [fixture({ budget: 403 }), request(), 403],
    [fixture({ budget: 429 }), request(), 429],
  ]) {
    assert.equal((await handleVisualAgent(r, d)).status, status);
    assert.ok(d.calls.every((c) => !c.url.includes("googleapis")));
  }
});
test("rejects malformed coordinates, private thoughts and invalid text", () => {
  for (const value of [-1, 1001, NaN, Infinity, "500"])
    assert.throws(() =>
      validateAction({
        action: "click",
        rationale: "Open",
        target_x: value,
        target_y: 0,
      }),
    );
  assert.throws(() =>
    validateAction({ action: "done", rationale: "Done", thought: "hidden" }),
  );
  assert.throws(() =>
    validateAction({
      action: "input_text",
      rationale: "Type",
      target_x: 1,
      target_y: 1,
    }),
  );
  assert.throws(() =>
    validateAction({
      action: "drag_scroll",
      rationale: "Scroll",
      target_x: 1,
      target_y: 1,
    }),
  );
});
test("rejects oversized or unauthorized screen requests before quota reservation", async () => {
  for (const change of [
    { screen: "payment" },
    { local_choices: true },
    { step: 13 },
    { goal: "x".repeat(4001) },
    { image: "x".repeat(2000001) },
    { targets: [{ label: "x", capability: "execute", bounds: [0, 0, 1, 1] }] },
  ]) {
    const d = fixture();
    assert.equal(
      (await handleVisualAgent(request({ ...payload, ...change }), d)).status,
      400,
    );
    assert.equal(d.calls.length, 1);
  }
});
test("provider failures redact secrets, bounded transient retry only", async () => {
  for (const [status, count] of [
    [503, 5],
    [429, 3],
    [400, 3],
  ]) {
    const d = fixture({ upstream: status });
    const r = await handleVisualAgent(request(), d);
    assert.equal(r.status, status === 429 ? 429 : 503);
    assert.ok(!(await r.text()).includes("secret-fixture"));
    assert.equal(d.calls.length, count);
  }
});
test("invalid model output never becomes an action", async () => {
  const d = fixture({
    reply: {
      action: "click",
      rationale: "Click",
      target_x: 1001,
      target_y: 10,
    },
  });
  assert.equal((await handleVisualAgent(request(), d)).status, 502);
});

test("clarification and customer reply stay in bounded untrusted context", async () => {
  const d = fixture({reply:{action:"ask_user",rationale:"Which day works for you?"}});
  const history = [{action:"ask_user",question:"Which address?",reply:"My default home address"}];
  const r = await handleVisualAgent(request({...payload, history, blocked_bounds:[10,20,800,300]}),d);
  assert.equal(r.status,200);
  assert.equal((await r.json()).action,"ask_user");
  const context=JSON.parse(JSON.parse(d.calls[2].init.body).contents[0].parts[0].text);
  assert.deepEqual(context.history,history);
  assert.deepEqual(context.blocked_bounds,[10,20,800,300]);
  assert.match(SYSTEM_INSTRUCTION,/Never ask for passwords/);
});
test("invalid panel rectangles are rejected before reserving quota", async () => {
  for(const bounds of [[0,0,0,20],[10,20,9,50],[0,50,20,10],[0,0,1001,300],null]) {
    const d=fixture();
    assert.equal((await handleVisualAgent(request({...payload,blocked_bounds:bounds}),d)).status,400);
    assert.equal(d.calls.length,1);
  }
});


test("transient recovery backs off, switches model and reserves quota once", async () => {
  const d=fixture(); const original=d.fetch; let modelCalls=0;const delays=[];const events=[];
  d.sleep=async ms=>delays.push(ms);d.log=e=>events.push(e);
  d.fetch=async(url,init)=>{
    if(url.includes('googleapis') && modelCalls++===0){d.calls.push({url,init});return Response.json({error:{status:'UNAVAILABLE',message:'private content'}},{status:503});}
    return original(url,init);
  };
  assert.equal((await handleVisualAgent(request(),d)).status,200);
  assert.equal(delays.length,1);assert.ok(delays[0]>=1000);
  assert.match(d.calls.at(-1).url,/gemini-3.1-flash-lite/);
  assert.equal(d.calls.filter(c=>c.url.includes('/rpc/')).length,1);
  assert.equal(events[0].upstream_status,'UNAVAILABLE');
  assert.ok(!JSON.stringify(events).includes('private content'));
});
test("quota, key and model errors have distinct customer messages without retries",async()=>{
  for(const [status,pattern] of [[429,/usage limit/],[403,/key was rejected/],[404,/model is unavailable/],[400,/request configuration/]]){
    const d=fixture({upstream:status});const r=await handleVisualAgent(request(),d);
    assert.match((await r.json()).error,pattern);assert.equal(d.calls.length,status===404?4:3);
  }
});
test("long Retry-After does not exceed the request deadline",async()=>{
  const d=fixture();const original=d.fetch;let slept=false;
  d.sleep=async()=>{slept=true;};
  d.fetch=(url,init)=>url.includes('googleapis')?Promise.resolve(new Response('',{status:503,headers:{'retry-after':'60'}})):original(url,init);
  assert.equal((await handleVisualAgent(request(),d)).status,503);assert.equal(slept,false);
});

test('database errors and expired runs do not masquerade as quota exhaustion', async () => {
  for (const [code, status] of [['PGRST202',503],['22023',409],['42501',403]]) {
    const d = fixture(), original = d.fetch;
    d.fetch = (url, init) => url.includes('/rpc/')
      ? Promise.resolve(Response.json({code},{status:400})) : original(url,init);
    const response = await handleVisualAgent(request(),d);
    assert.equal(response.status,status);
    assert.doesNotMatch((await response.json()).error,/limit reached/i);
  }
});

test('a too-fast unreserved step waits once and generates only one action', async () => {
  const d = fixture(), original = d.fetch, delays = [];
  let reserves = 0;
  d.sleep = async ms => delays.push(ms);
  d.fetch = (url, init) => url.includes('/rpc/') && reserves++ === 0
    ? Promise.resolve(Response.json({code:'P0001',message:'Agent is moving too quickly.'},{status:400}))
    : original(url,init);
  const result = await handleVisualAgent(request({...payload,step:2}),d);
  assert.equal(result.status,200);
  assert.deepEqual(delays,[1050]);
  assert.equal(d.calls.filter(c=>c.url.includes('googleapis')).length,1);
});

test('Gemini requests a scroll by direction with no endpoint fields, even across Malaysia midnight', async () => {
  const d = fixture({reply:{action:'scroll_down', rationale:'Find the available services.'}});
  d.now = () => Date.parse('2026-12-02T16:05:00Z');
  const response = await handleVisualAgent(request({...payload, blocked_bounds:[300,0,1000,600]}), d);
  assert.equal(response.status,200);
  const gesture = await response.json();
  assert.equal(gesture.action,'drag_scroll');
  assert.equal(gesture.target_x, gesture.end_x);
  assert.ok(gesture.target_x < 300 && gesture.target_y > gesture.end_y);
  const body = JSON.parse(d.calls.at(-1).init.body);
  assert.equal(JSON.parse(body.contents[0].parts[0].text).today_malaysia,'2026-12-03');
  assert.ok(!body.generationConfig.responseSchema.properties.action.enum.includes('drag_scroll'));
});

test('scroll upwards ignores model coordinates and hands off when the panel covers the content', async () => {
  const d = fixture({reply:{action:'scroll_up', rationale:'Read the provider details.', target_x:0, target_y:0}});
  const gesture = await (await handleVisualAgent(request(),d)).json();
  assert.equal(gesture.action,'drag_scroll');
  assert.ok(gesture.end_y > gesture.target_y && gesture.target_x > 0);
  const blocked = await (await handleVisualAgent(request({...payload,blocked_bounds:[0,200,1000,800]}),d)).json();
  assert.equal(blocked.action, 'handoff');
  assert.match(blocked.rationale, /panel/);
});

test('native list reports its extent and receives a page direction even behind the panel', async () => {
  const scroll_state = {up:false, down:true};
  const d = fixture({reply:{action:'scroll_down',rationale:'Find the appointment times.'}});
  const r = await handleVisualAgent(request({...payload, scroll_state, blocked_bounds:[0,250,1000,750]}), d);
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), {action:'scroll_down',rationale:'Find the appointment times.'});
  const model = JSON.parse(d.calls[2].init.body);
  assert.deepEqual(JSON.parse(model.contents[0].parts[0].text).scroll_state, scroll_state);
});

test('malformed scroll state is rejected before reserving a step', async () => {
  const d = fixture();
  const r = await handleVisualAgent(request({...payload, scroll_state:{up:false, down:'yes'}}), d);
  assert.equal(r.status, 400);
  assert.equal(d.calls.length, 1);
});

test('booking selection carries the chosen slot between pages and rejects extra fields', async () => {
  const booking_selection = {date:'2026-12-03',time:'14:00:00',address_label:'Home'};
  const body = {...payload, screen:'booking_form', booking_selection};
  const d = fixture();
  assert.equal((await handleVisualAgent(request(body), d)).status, 200);
  const model = JSON.parse(d.calls[2].init.body);
  assert.deepEqual(JSON.parse(model.contents[0].parts[0].text).booking_selection, booking_selection);
  for (const invalid of [{...body, screen:'provider'},
      {...body, booking_selection:{...booking_selection, street:'unrequested'}}]) {
    const denied = fixture();
    assert.equal((await handleVisualAgent(request(invalid), denied)).status, 400);
    assert.equal(denied.calls.length, 1);
  }
});
