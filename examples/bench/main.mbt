///|
fn analyze_batch(cases : Array[(@moon_glsl.ShaderStage, String)]) -> Unit {
  for item in cases {
    let (stage, source) = item
    let report = @moon_glsl.analyze(source, stage)
    if !report.is_ok() {
      abort(report.render_diagnostics(source))
    }
  }
}

///|
fn main {
  let cases = valid_cases()
  let mut bytes = 0
  for item in cases {
    bytes += @utf8.encode(item.1).length()
  }
  let rounds = 8
  for _ in 0..<2 {
    analyze_batch(cases)
  }
  let mut elapsed_us = 0.0
  for i in 0..<rounds {
    let start = @clock.monotonic_clock_start()
    analyze_batch(cases)
    let us = @clock.monotonic_clock_end(start)
    elapsed_us += us
    println(
      "round \{i + 1}: \{us} us, \{cases.length().to_double() * 1000000.0 / us} shaders/s",
    )
  }
  let count = cases.length() * rounds
  let kib = (bytes * rounds).to_double() / 1024.0
  println(
    "analyze: \{cases.length()} shaders/batch, \{rounds} timed batches, \{count} shaders, \{kib} KiB",
  )
  println(
    "total \{elapsed_us / 1000.0} ms, \{count.to_double() * 1000000.0 / elapsed_us} shaders/s, \{kib * 1000000.0 / (1024.0 * elapsed_us)} MiB/s, \{elapsed_us / count.to_double()} us/shader",
  )
}
