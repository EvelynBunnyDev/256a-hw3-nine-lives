//-----------------------------------------------------------------------------
// name: sketches.ck
// desc: chugl mockups of the three milestone a designs, one per run.
//       a = eyes in the dark (grid), b = rooftop turntable (circle),
//       c = cat tower (vertical). each run saves one still and quits.
// author: Evelyn Song
// date: fall 2026
// run: chuck sketches.ck:a   (or :b, :c)  -> writes sketch-a.png next to this file
//-----------------------------------------------------------------------------
@import "../util.ck"

// which sketch to draw: the text after the colon in `chuck sketches.ck:b`
"a" => string which;
if( me.args() > 0 ) me.arg( 0 ) => which;

GWindow.windowed( 960, 720 );
// pin the window to 4:3 so every sketch frames the same and HW below stays true
GWindow.sizeLimits( 960, 720, 960, 720, @(4, 3) );
GG.camera().orthographic();
GG.camera().viewSize( 10 );
GG.bloom( true );
GG.bloomPass().threshold( 1.0 );     // only HDR colors (> 1) bloom, so glow is opt-in
GG.bloomPass().intensity( 0.8 );
GG.bloomPass().radius( 0.85 );

GGen scene --> GG.scene();
6.6667 => float HW;       // half the visible width: viewSize 10 is the height, x 4/3

// palette as sRGB hex; Col.hex converts to the linear values chugl renders with
Col.hex( 0x0b0d1a ) => vec3 NIGHT;
Col.hex( 0x1b1f3d ) => vec3 INDIGO;
Col.hex( 0x2a2f55 ) => vec3 DUSK;
Col.hex( 0xffb347 ) => vec3 AMBER;
Col.hex( 0xff4f9a ) => vec3 PINK;
Col.hex( 0xe8e4d8 ) => vec3 INK;
[ Col.hex( 0xffb347 ), Col.hex( 0xffd36e ), Col.hex( 0xf2a65a ), Col.hex( 0x9be37a ),
  Col.hex( 0xa8c8ff ), Col.hex( 0x7fd6ff ), Col.hex( 0xc59bff ), Col.hex( 0xffe9a8 ) ] @=> vec3 EYES[];

// the nine lives starter set: 8 cats x 16 steps (same grooves as sequencer.ck),
// so each sketch shows the real song instead of random dots
[ [4,0,0,0, 0,0,0,0, 0,0,3,0, 0,0,0,0],
  [1,0,3,0, 1,0,3,1, 1,0,3,0, 1,0,4,0],
  [0,0,0,0, 0,0,0,0, 4,0,0,0, 0,0,0,0],
  [1,0,0,0, 0,0,1,0, 0,0,8,0, 0,0,5,0],
  [2,0,0,1, 0,0,1,0, 0,0,1,0, 3,0,0,0],
  [5,0,0,3, 0,0,5,0, 8,0,7,0, 5,0,3,0],
  [0,0,1,0, 0,0,3,0, 0,0,1,0, 0,0,4,0],
  [1,0,0,5, 0,0,3,0, 8,0,0,5, 0,0,3,0] ] @=> int PAT[][];

// background, a little larger than the view so no edge shows
Mk.rect( scene, 2 * HW + 1, 11, Mk.mat( NIGHT ) ).posZ( -1 );

// ---- helpers -----------------------------------------------------------------
// a line of caption text in the ink color. left = 1 anchors it at its left
// edge (default is centred); returns the GText so a caller can re-anchor it.
// z 0.9 keeps text in front of every shape.
fun GText label( string s, float x, float y, float size, float alpha, int left )
{
    GText t --> scene; t.text( s ); t.size( size );
    t.color( @(INK.x, INK.y, INK.z, alpha) );
    if( left ) t.controlPoints( @(0, 0.5) );
    t.pos( @(x, y, 0.9) );
    return t;
}

// a pair of almond eyes; glow > 1 blooms. s is one eye's radius; the eyes sit
// 1.7 radii either side of x. glow scales the color itself, which is how one
// eye becomes HDR and the rest stay dim without a separate light.
fun void eyes( GGen p, float x, float y, float s, vec3 c, float glow )
{
    // k = -1 then 1: left eye, right eye
    for( -1 => int k; k <= 1; 2 +=> k )
    {
        Mk.circle( p, s, Mk.mat( c * glow ) ) @=> GMesh e;
        // squash the circle vertically into an almond
        e.pos( @(x + k * s * 1.7, y, 0.5) ); e.sca( @(1, 0.62, 1) );
    }
}

// a sitting cat seen from the front, s = height, (x, y) = where it sits.
// every size is a fraction of s, so one function draws kittens and tower cats.
// returns the group so a caller could move it.
fun GGen cat( GGen p, float x, float y, float s, vec3 body, vec3 eye, float glow )
{
    GGen g --> p; g.pos( @(x, y, 0.3) );
    Mk.mat( body ) @=> FlatMaterial m;
    // body, then head (a hair in front), then two triangle ears
    Mk.circle( g, 0.30 * s, m ).pos( @(0, 0.30 * s, 0) );
    Mk.circle( g, 0.21 * s, m ).pos( @(0, 0.70 * s, 0.01) );
    Mk.poly( g, [ @(-0.20 * s, 0.76 * s), @(-0.17 * s, 1.0 * s), @(-0.04 * s, 0.86 * s) ], m );
    Mk.poly( g, [ @(0.20 * s, 0.76 * s), @(0.17 * s, 1.0 * s), @(0.04 * s, 0.86 * s) ], m );
    GLines tail --> g; tail.width( 0.05 * s ); tail.color( body );
    tail.positions( [ @(0.25 * s, 0.08 * s), @(0.45 * s, 0.12 * s), @(0.52 * s, 0.32 * s), @(0.44 * s, 0.50 * s) ] );
    eyes( g, 0, 0.71 * s, 0.045 * s, eye, glow );
    return g;
}

// a circle outline of radius r and line width w, at depth z.
// 65 points for 64 segments: the last point repeats the first to close the loop.
fun void ring( GGen p, float r, float w, vec3 c, float z )
{
    vec2 pts[65];
    for( 0 => int i; i <= 64; i++ ) @(r * Math.cos( i * 2 * pi / 64 ), r * Math.sin( i * 2 * pi / 64 )) => pts[i];
    GLines l --> p; l.positions( pts ); l.width( w ); l.color( c ); l.posZ( z );
}

// ---- a, eyes in the dark ---------------------------------------------------------
// design a: a plain grid where every step is a pair of eyes. rests are dim,
// lit cells glow with their value, and the playhead column blooms.
// (the grid is the idea nine lives kept.)
fun void sketchA()
{
    label( "a, eyes in the dark", -HW + 0.45, 4.45, 0.30, 0.9, 1 );
    label( "rows are cats. columns are 16 steps. the flashlight is the playhead.", -HW + 0.45, 3.95, 0.17, 0.55, 1 );

    -4.3 => float x0; 0.68 => float dx; 3.0 => float y0; 0.82 => float dy;
    6 => int head;   // playhead column

    // flashlight: a beam from above, widening onto the playhead column
    x0 + head * dx => float bx;
    Mk.poly( scene, [ @(bx - 0.08, 3.55), @(bx + 0.08, 3.55), @(bx + 0.42, -4.0), @(bx - 0.42, -4.0) ], Mk.mat( DUSK ) ).posZ( -0.5 );
    Mk.poly( scene, [ @(bx - 0.04, 3.55), @(bx + 0.04, 3.55), @(bx + 0.26, -4.0), @(bx - 0.26, -4.0) ], Mk.mat( Col.hex( 0x363c6a ) ) ).posZ( -0.45 );

    for( 0 => int r; r < 8; r++ )
    {
        y0 - r * dy => float y;
        // the cat this row belongs to, at the left edge
        cat( scene, -5.55, y - 0.36, 0.72, INDIGO, EYES[r], 1.6 );
        for( 0 => int c; c < 16; c++ )
        {
            x0 + c * dx => float x;
            PAT[r][c] => int v;
            // rest: small and grey. on the playhead: 4x, well past the bloom
            // threshold. otherwise brightness tracks the value, staying under 1
            if( v == 0 ) eyes( scene, x, y, 0.055, DUSK, 1.0 );
            else if( c == head ) eyes( scene, x, y, 0.085, EYES[r], 4.0 );
            else eyes( scene, x, y, 0.065, EYES[r], 0.55 + 0.12 * Math.min( v, 4 ) );
        }
    }
    // step numbers along the bottom
    for( 0 => int c; c < 16; 4 +=> c ) label( "" + (c + 1), x0 + c * dx, -3.75, 0.15, 0.4, 0 );
    label( "click to wake a pair. scroll to change its value. the moon is the tempo.", -HW + 0.45, -4.5, 0.15, 0.45, 1 );
    GMesh moon; Mk.circle( scene, 0.42, Mk.mat( Col.hex( 0xd9d2b4 ) ) ) @=> moon; moon.pos( @(5.6, 4.25, 0) );
}

// ---- b, rooftop turntable ----------------------------------------------------------
// design b: the grid wrapped onto a record. each ring is a track, each angle a
// step, and the playhead is a beam sweeping round from the centre.
fun void sketchB()
{
    label( "b, rooftop turntable", -HW + 0.45, 4.45, 0.30, 0.9, 1 );
    label( "radius is the track. angle is the step.", -HW + 0.45, 3.95, 0.17, 0.55, 1 );
    label( "rotation is the tempo.", -HW + 0.45, 3.62, 0.17, 0.55, 1 );

    GGen deck --> scene; deck.pos( @(0.3, -0.45, 0) );
    Mk.circle( deck, 4.15, Mk.mat( Col.hex( 0x07080f ) ) ).posZ( -0.3 );
    for( 0 => int i; i < 14; i++ ) ring( deck, 1.15 + i * 0.21, 0.012, Col.hex( 0x15182c ), -0.25 );

    // disco ball label in the middle: a grid of facets
    Mk.circle( deck, 0.9, Mk.mat( Col.hex( 0x3a3f6b ) ) ).posZ( -0.2 );
    for( -3 => int i; i <= 3; i++ ) for( -3 => int j; j <= 3; j++ )
    {
        // keep only facets inside a radius of about 3 cells, so the grid reads round
        if( i * i + j * j > 10 ) continue;
        // random facet brightness; about one in ten goes to 3 and blooms like a glint
        Math.random2f( 0.35, 1.0 ) => float b;
        if( Math.random2( 0, 9 ) == 0 ) 3.0 => b;
        Mk.rect( deck, 0.2, 0.2, Mk.mat( Col.hex( 0xc9cbe0 ) * b ) ).pos( @(i * 0.23, j * 0.23, -0.1) );
    }

    // the playhead: a beam swept from the centre, like light off the ball
    12 => int head;
    // step -> angle: step 0 at twelve o'clock, then clockwise (hence the minus)
    -(head / 16.0) * 2 * pi + pi / 2 => float ha;
    // a thin wedge, 0.12 rad either side of the playhead angle
    Mk.poly( deck, [ @(0, 0), @(4.2 * Math.cos( ha - 0.12 ), 4.2 * Math.sin( ha - 0.12 )), @(4.2 * Math.cos( ha + 0.12 ), 4.2 * Math.sin( ha + 0.12 )) ],
             Mk.mat( Col.hex( 0x232849 ) ) ).posZ( -0.15 );

    // six rings of cats, inner = kick, outer = mew
    for( 0 => int r; r < 6; r++ )
    {
        1.35 + r * 0.52 => float rad;
        ring( deck, rad, 0.02, Col.hex( 0x262b4f ), -0.05 );
        for( 0 => int c; c < 16; c++ )
        {
            -(c / 16.0) * 2 * pi + pi / 2 => float a;
            @(rad * Math.cos( a ), rad * Math.sin( a )) => vec2 q;
            PAT[r][c] => int v;
            // rests are tiny dots; lit steps get a whole cat, its feet on the ring
            if( v == 0 ) Mk.circle( deck, 0.035, Mk.mat( DUSK ) ).pos( @(q.x, q.y, 0) );
            else
            {
                (c == head) ? 4.0 : 0.9 => float glow;
                cat( deck, q.x, q.y - 0.17, 0.36, INDIGO, EYES[r], glow );
            }
        }
    }
    // tonearm, top right
    GLines arm --> scene; arm.width( 0.09 ); arm.color( Col.hex( 0x6b6f8f ) );
    arm.positions( [ @(5.6, 3.3), @(5.2, 0.4), @(3.6, -1.6) ] );
    Mk.circle( scene, 0.32, Mk.mat( Col.hex( 0x6b6f8f ) ) ).pos( @(5.6, 3.3, 0.2) );
    Mk.rect( scene, 0.34, 0.2, Mk.mat( Col.hex( 0x9a9db8 ) ) ).pos( @(3.6, -1.6, 0.2) );
    // anchored at its right edge so it hugs the right margin
    label( "scratch the record to drag time.", HW - 0.45, -4.5, 0.15, 0.45, 0 ).controlPoints( @(1, 0.5) );
    label( "drop a cat on a ring to add a step.", -HW + 0.45, -4.5, 0.15, 0.45, 1 );
}

// ---- c, cat tower -------------------------------------------------------------------
// design c: a vertical layout for melody. perches at note heights, one cat
// jumping between them, and drums as toys hanging off the perches.
fun void sketchC()
{
    label( "c, cat tower", -HW + 0.45, 4.45, 0.30, 0.9, 1 );
    label( "height is pitch. the jump arc is the note length.", -HW + 0.45, 3.95, 0.17, 0.55, 1 );
    label( "gravity is the tempo.", -HW + 0.45, 3.62, 0.17, 0.55, 1 );

    Col.hex( 0x6e5a45 ) => vec3 SISAL;
    Col.hex( 0x3d3550 ) => vec3 WOOD;
    // pitch axis on the left: one octave, 0.82 apart, the same spacing the perches use
    [ "c", "d", "e", "f", "g", "a", "b", "c" ] @=> string notes[];
    for( 0 => int i; i < 8; i++ )
    {
        -3.4 + i * 0.82 => float y;
        label( notes[i], -5.7, y, 0.18, 0.45, 0 );
        Mk.rect( scene, 0.25, 0.012, Mk.mat( DUSK ) ).pos( @(-5.3, y, 0) );
    }
    // post with sisal wraps, and a base
    Mk.rect( scene, 0.7, 6.6, Mk.mat( SISAL ) ).pos( @(0, -0.6, -0.2) );
    // 32 darker stripes up the post read as wrapped rope
    for( 0 => int i; i < 32; i++ ) Mk.rect( scene, 0.7, 0.03, Mk.mat( SISAL * 0.6 ) ).pos( @(0, -3.8 + i * 0.205, -0.15) );
    Mk.rect( scene, 5.0, 0.35, Mk.mat( WOOD ) ).pos( @(0, -3.95, 0) );

    // perches: side, note index (0..7)
    [ [-1, 1], [1, 2], [-1, 4], [1, 5], [-1, 7], [1, 3], [-1, 0], [1, 7] ] @=> int P[][];
    vec2 top[8];
    for( 0 => int i; i < 8; i++ )
    {
        // distance from the post cycles through three lengths so perches don't stack
        P[i][0] * (1.1 + (i % 3) * 0.55) => float x;
        -3.4 + P[i][1] * 0.82 => float y;
        // the perch, plus a strut back to the post (width |x| - 0.35 ends at its edge)
        Mk.rect( scene, 1.5, 0.16, Mk.mat( WOOD ) ).pos( @(x, y, 0) );
        Mk.rect( scene, Math.fabs( x ) - 0.35, 0.07, Mk.mat( WOOD * 0.8 ) ).pos( @(x / 2, y - 0.1, -0.1) );
        @(x, y + 0.08) => top[i];   // where a cat sits: the perch's top face
    }
    // the melody cat on its perch, a ghost of where it jumped from, and the arc between
    // the cat now (eyes bloom at 3.5) and its dim ghost on the perch it left
    cat( scene, top[4].x, top[4].y, 0.9, INDIGO, AMBER, 3.5 );
    cat( scene, top[3].x, top[3].y, 0.9, Col.hex( 0x111427 ), AMBER, 0.35 );
    vec2 arc[24];
    for( 0 => int i; i < 24; i++ )
    {
        i / 23.0 => float t;
        top[3].x + (top[4].x - top[3].x) * t => float x;
        // straight line between the two heads plus a parabola: 4t(1-t) peaks at
        // 1 halfway, so the jump rises 1.1 above the line
        top[3].y + 0.6 + (top[4].y - top[3].y) * t + 1.1 * 4 * t * (1 - t) => float y;
        // every other point, so the arc is dotted; 1.4x amber blooms slightly
        if( i % 2 == 0 ) Mk.circle( scene, 0.04, Mk.mat( AMBER * 1.4 ) ).pos( @(x, y, 0.4) );
    }
    label( "one jump = one note", top[4].x - 0.3, top[4].y - 0.5, 0.15, 0.55, 0 );

    // drums: toys hanging from the perches, batted by paws
    [ 2, 5, 7 ] @=> int toyPerch[];
    for( 0 => int k; k < 3; k++ )
    {
        top[toyPerch[k]] => vec2 q;
        GLines s --> scene; s.width( 0.02 ); s.color( Col.hex( 0x8a8aa8 ) );
        s.positions( [ @(q.x + 0.55, q.y - 0.1), @(q.x + 0.55, q.y - 1.0) ] );
        // the middle toy is the one being hit: pink at 3x so it blooms; the others rest
        Mk.circle( scene, 0.15, Mk.mat( (k == 1 ? PINK : EYES[k + 2]) * (k == 1 ? 3.0 : 0.8) ) ).pos( @(q.x + 0.55, q.y - 1.12, 0.3) );
    }
    cat( scene, top[1].x - 0.1, top[1].y, 0.62, INDIGO, EYES[2], 1.2 );
    label( "drums are paws batting the hanging toys.", HW - 0.45, -4.5, 0.15, 0.45, 0 ).controlPoints( @(1, 0.5) );
    label( "heavier cats, slower songs.", -HW + 0.45, -4.5, 0.15, 0.45, 1 );
}

if( which == "b" ) sketchB(); else if( which == "c" ) sketchC(); else sketchA();

// ---- save one still (same capture trick as main.ck: a second output pass into our texture)
// the window can't be read back, so a second OutputPass takes the same bloomed
// hdr image the screen pass gets, tonemaps it, and renders it into a texture
// we own, which can be saved.
// macOS applies the window size a few frames late; wait for 4:3, then let it settle
while( Math.fabs( GG.camera().aspect() - 4.0 / 3 ) > 0.01 ) GG.nextFrame() => now;
repeat( 5 ) GG.nextFrame() => now;
OutputPass cap; GG.outputPass() --> cap; cap.input( GG.bloomPass().colorOutput() );
// framebuffer size, not window size: on a retina display it's twice as many pixels
GWindow.framebufferSize() => vec2 fb;
// no mip chain: the texture is only ever saved, never sampled smaller
TextureDesc d; fb.x $ int => d.width; fb.y $ int => d.height; 0 => d.mips;
Texture tex( d ); cap.colorOutput( tex );
// render a few frames so the texture holds a finished image before saving
repeat( 6 ) GG.nextFrame() => now;
me.dir() + "sketch-" + which + ".png" => string path;
tex.save( path );
// the save goes through the render thread; a few more frames let it finish before me.exit()
repeat( 6 ) GG.nextFrame() => now;
<<< "[sketches] saved", path, fb >>>;
me.exit();
