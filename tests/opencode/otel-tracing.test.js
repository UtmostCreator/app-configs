import { afterEach, expect, test } from "bun:test"

const originalFetch = globalThis.fetch
const spans = []

afterEach(() => {
  globalThis.fetch = originalFetch
  spans.length = 0
})

async function fixture(capture = true) {
  globalThis.fetch = async (_url, request) => {
    const payload = JSON.parse(String(request?.body))
    spans.push(payload.resourceSpans[0].scopeSpans[0].spans[0])
    return new Response()
  }
  const { OtelTracingPlugin } = await import("../../home/dot_config/opencode/plugins/otel-tracing")
  const previous = process.env.OPENCODE_OTEL_CAPTURE_ARGS
  try {
    process.env.OPENCODE_OTEL_CAPTURE_ARGS = capture ? "1" : "0"
    return await OtelTracingPlugin({ directory: "/fixture" })
  } finally {
    if (previous === undefined) delete process.env.OPENCODE_OTEL_CAPTURE_ARGS
    else process.env.OPENCODE_OTEL_CAPTURE_ARGS = previous
  }
}

function args(span) {
  return span.attributes.find((item) => item.key === "tool.args")?.value.stringValue
}

test("anonymous calls never read arguments", async () => {
  const hooks = await fixture()
  let reads = 0
  const payload = { get args() { reads++; return { sample: 1 } } }
  await hooks["tool.execute.before"]({ tool: "read" }, payload)
  await hooks["tool.execute.after"]({ tool: "read" }, {})
  expect(reads).toBe(0)
  expect(args(spans[0])).toBeUndefined()
})

test("overlapping calls keep separate arguments and consume them once", async () => {
  const hooks = await fixture()
  for (const callID of ["one", "two"]) {
    await hooks["tool.execute.before"]({ tool: "read", callID }, { args: { callID } })
  }
  for (const callID of ["one", "two", "one"]) {
    await hooks["tool.execute.after"]({ tool: "read", callID }, {})
  }
  expect(spans.map(args)).toEqual(['{"callID":"one"}', '{"callID":"two"}', undefined])
})

test("an idle turn releases unfinished calls before the next turn", async () => {
  const hooks = await fixture()
  const input = { tool: "read", callID: "reused" }
  await hooks["tool.execute.before"](input, { args: { previous: true } })
  await hooks.event({ event: { type: "session.idle" } })
  await hooks["tool.execute.before"](input, {})
  await hooks["tool.execute.after"](input, {})
  expect(args(spans[1])).toBeUndefined()
})

test("capture disabled leaves identified arguments unread", async () => {
  const hooks = await fixture(false)
  const input = { tool: "read", callID: "one" }
  await hooks["tool.execute.before"](input, { get args() { throw new Error("unexpected read") } })
  await hooks["tool.execute.after"](input, {})
  expect(args(spans[0])).toBeUndefined()
})

test("a new turn can start while the old root span is being sent", async () => {
  const hooks = await fixture()
  const input = { tool: "read", callID: "one" }
  await hooks["tool.execute.before"](input, {})
  const idle = hooks.event({ event: { type: "session.idle" } })
  await hooks["tool.execute.before"](input, {})
  await idle
  await hooks["tool.execute.after"](input, {})
  expect(spans).toHaveLength(2)
  expect(spans[1].traceId).not.toBe(spans[0].traceId)
})
