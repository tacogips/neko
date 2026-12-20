package neko

import "core:unicode/utf8"
import "core:mem"

Rect :: struct {x,y,w,h: int}
Axis :: enum {Horizontal, Vertical}
Style :: enum u8 {Normal, Title, Accent, Muted, Warning, Selected}

// Cut a fixed leading region off a valid viewport, leaving a flexible rest.
split :: proc "contextless" (area: Rect, axis: Axis, requested: int) -> (first, rest: Rect) {
	first, rest = area, area
	if axis == .Horizontal {
		first.w = clamp(requested,0,area.w)
		rest.x += first.w
		rest.w -= first.w
	} else {
		first.h = clamp(requested,0,area.h)
		rest.y += first.h
		rest.h -= first.h
	}
	return
}

Cell :: struct {
	bytes: [32]u8,
	n: u8,
	span: u8, // 2 starts a wide glyph, 1 continues one, 0 is an ordinary cell
	style: Style,
}

Screen :: struct {
	width, height: int,
	current, previous: []Cell,
	storage: []Cell,
	allocator: mem.Allocator,
	dirty: bool,
}

// Build replacement buffers before releasing the old ones.
resize :: proc(s: ^Screen, width,height: int, allocator := context.allocator) -> bool {
	if width <= 0 || height <= 0 || width > 4096 || height > 4096 || width*height > 1<<20 {return false}
	if s.width == width && s.height == height {return true}
	n := width*height
	data, err := make([]Cell,2*n,allocator)
	if err != nil {return false}
	destroy(s)
	s^ = {width,height,data[:n],data[n:],data,allocator,true}
	return true
}

destroy :: proc(s: ^Screen) {
	if s.storage != nil {delete(s.storage,s.allocator)}
	s^ = {}
}

begin :: proc(s: ^Screen) -> Rect {
	for &cell in s.current {cell = {}}
	return {0,0,s.width,s.height}
}

@(private)
clear_glyph :: proc(row: []Cell, x: int) {
	if row[x].span == 2 {row[x+1] = {}}
	if row[x].span == 1 {row[x-1] = {}}
	row[x] = {}
}

@(private)
safe_cluster :: proc(text: string) -> bool {
	for r in text {
		if r < 32 || (r >= 127 && r <= 159) {return false}
	}
	return true
}

// Draw a single clipped line. Coordinates are absolute cell positions.
// A cluster crossing the right edge is never drawn partially.
line :: proc(s: ^Screen, area: Rect, value: string, style := Style.Normal) -> int {
	if area.y < 0 || area.y >= s.height || area.x < 0 || area.x >= s.width ||
	   area.h <= 0 || area.w <= 0 || !utf8.valid_string(value) {return 0}
	row := s.current[area.y*s.width:][:s.width]
	x := area.x
	right := x + min(area.w,s.width-x)
	it := utf8.decode_grapheme_iterator_make(value)
	for text,g in utf8.decode_grapheme_iterate(&it) {
		if x >= right {break}
		c := Cell{style=style}
		width := g.width
		glyph := text
		if !safe_cluster(text) || width < 1 || width > 2 || len(text) > len(c.bytes) {
			glyph, width = "?", 1
		}
		if width > right-x {break}
		clear_glyph(row,x)
		if width == 2 {
			clear_glyph(row,x+1)
			row[x+1].span = 1
			c.span = 2
		}
		c.n = u8(copy(c.bytes[:],transmute([]u8)glyph))
		row[x] = c
		x += width
	}
	return x-area.x
}
