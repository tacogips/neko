module frame {
  var op: str
  var glyph: int
  var dirty: bool
  var last: int
  var full: bool
  var emitted: bool
  action init = all {op'="init", glyph'=0, dirty'=true, last'=0, full'=false, emitted'=false}
  action render(n: int, refusal: bool): bool = {
    val writing = dirty or last != n
    val rejected = writing and refusal
    all {
      op'=if (refusal) "refuse" else "paint", glyph'=n,
      emitted'=writing, full'=dirty, dirty'=rejected,
      last'=if (rejected) last else n
    }
  }
  action step = {
    nondet n = Set(0,1,2,3).oneOf()
    nondet refusal = Set(false,true).oneOf()
    render(n,refusal)
  }
  val safe = (dirty or last == glyph) and (not(full) or emitted)
  run retryTest = init.then(render(1,false)).then(render(2,true)).then(render(1,false))
    .expect(full and emitted).then(render(1,false)).expect(not(emitted))
}
