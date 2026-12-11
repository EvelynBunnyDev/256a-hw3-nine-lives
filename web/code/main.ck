//-----------------------------------------------------------------------------
// name: main.ck
// desc: nine lives: a sequencer for cats who rave.
//       Music 256A HW3, "Interactive AudioVisual Music Sequencer".
//
//       a dark Hong Kong rooftop. at first you only see one pair of eyes. the
//       eyes are the step lights: each cat is a track, the paw prints on
//       the floor in front of it are its 16 steps. every hidden "life" you
//       find wakes another cat or another trick, until the moon fills, the
//       night drops, and it all fades into dawn.
//
//       this file: wiring, the Input class (mouse/keys -> commands), the
//       Autopilot (a scripted performance for screenshots / a reference
//       take), screenshots, and the frame loop.
//
//       architecture (see the class diagram on the webpage):
//         Clock ──tick──> Sequencer ──play──> Instrument (one per Track) ──> Mixer ──> dac
//                                 └─ writes Track.hits / lastStep / cellHits
//         Cat / Floor / World  ── read Track + Night every frame (never call audio)
//         Input / Autopilot    ── commands -> Track rows, Night, Mixer, LifeManager
//         LifeManager          ── the nine lives + the acts (night/break/drop/dawn), on bar lines
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
//
// usage:
//   chuck main.ck                 play
//   chuck main.ck:auto            watch the scripted performance (~2 min)
//   chuck main.ck:auto:shots      ...and save screenshots into shots/
//   chuck main.ck:auto:rec        ...and record the audio to a wav
//   chuck main.ck:auto:kowloon    play a different saved set (sets/kowloon.txt)
//   chuck main.ck:auto:jingle     jingle bells, built from scratch (shows the controls)
//   ...:film                      also save every frame for tools/frames2mp4.swift
// requires ChucK 1.5.5+ with ChuGL (tested: chuck 1.5.5.6, macOS)
//-----------------------------------------------------------------------------
@import "util.ck"
@import "clock.ck"
@import "instruments.ck"
@import "mixer.ck"
@import "sequencer.ck"
@import "cat.ck"
@import "floor.ck"
@import "world.ck"
@import "lives.ck"

// ---- window + render setup ---------------------------------------------------
GWindow.title( "nine lives" );
// film mode picks its window size before anything is rendered, so the capture
// texture is made once (640x360 points = 1280x720 px on retina; png saving keeps up at 20 fps,
// full 1080p capture only manages ~10, so frames2mp4 upscales to 1920x1080)
0 => int FILM;
for( 0 => int i; i < me.args(); i++ ) if( me.arg( i ) == "film" ) 1 => FILM;
// sizeLimits pins min = max so the window can't be resized mid-film, and locks
// it to 16:9. GG.fps( 20 ) caps the frame rate at what png saving can sustain,
// so every rendered frame gets saved and none are dropped.
if( FILM ) { GWindow.windowed( 640, 360 ); GWindow.sizeLimits( 640, 360, 640, 360, @(16, 9) ); GG.fps( 20 ); }   // upscaled to 1080p for youtube
else GWindow.windowed( 1280, 800 );
// orthographic: the rooftop is a flat stage, so world units map straight to
// screen space and hit tests are simple 2d math
GG.camera().orthographic();
GG.camera().viewSize( 10 );          // world is 10 units tall (y = ±5), x = ±5 * aspect
GG.scene().backgroundColor( @(0, 0, 0) );
GG.bloom( true );
// colors are linear (see Col.hex), so 1.0 is plain white. anything brighter is
// HDR, and only the eyes are pushed above 1 while their instrument sounds, so
// bloom ends up meaning "this cat is playing".
GG.bloomPass().threshold( 1.0 );     // only HDR (> 1) things bloom: the eyes
GG.bloomPass().intensity( 0.75 );
GG.bloomPass().radius( 0.85 );

// ---- the system ------------------------------------------------------------------
// audio side first: the sequencer owns the tracks and instruments, and the
// graphics objects below get handles to those tracks so they can read them
Clock clock;
Harmony harmony;
Mixer mix;
Night night;
Sequencer seq;
seq.setup( clock, harmony, mix, night );

World world --> GG.scene();
world.setup( night, clock );
seq.kick @=> world.pulse;            // the ferris wheel cabins breathe with the kick's envelope
Floor floor --> GG.scene();

// the cats: eye color (their light), body, rim (moonlight), size.
// written as sRGB hex and converted to linear by Col.hex below.
// index = track: kick, hat, clap, bass, chords, meow, chip, old cat.
[ 0xffa53a, 0xdcff6a, 0xffe08a, 0xff6a2a, 0x9dffc8, 0x6fb6ff, 0x7dffe0, 0xffcf7a ] @=> int EYE[];
[ 0x26170d, 0x15151d, 0x08080b, 0x030304, 0x3a3d52, 0x413828, 0x0f1a1d, 0x201d20 ] @=> int BODY[];
[ 0x51404a, 0x343a66, 0x343a66, 0x252a4e, 0x6a70a0, 0x5d5a72, 0x2f4a5a, 0x3a3650 ] @=> int RIM[];
[ 1.25, 0.68, 0.95, 1.0, 1.15, 0.95, 0.9, 1.05 ] @=> float SIZE[];
vec3 eyeCols[8];
Cat cats[8];
for( 0 => int i; i < 8; i++ )
{
    Col.hex( EYE[i] ) => eyeCols[i];
    cats[i] --> GG.scene();
    cats[i].setup( seq.tracks[i], night, i, SIZE[i], eyeCols[i], Col.hex( BODY[i] ), Col.hex( RIM[i] ) );
}
// the paw rows reuse the eye colors, so each row reads as its cat's
floor.setup( seq, night, clock, eyeCols );

LifeManager lives;
lives.setup( seq, night, clock, mix, harmony, world );

// layout follows the window's aspect ratio
0.0 => float halfW;
// recomputes everything that depends on screen width: the skyline, the paw
// grid, and where each cat sits on the ledge. called once at start and again
// whenever the aspect changes (resize, fullscreen), since an ortho camera with
// a fixed height shows more or less world in x.
fun void layout()
{
    5.0 * GG.camera().aspect() => halfW;
    world.layout( halfW );
    floor.layout( halfW );
    // spread 8 cats evenly between a 1.65 left margin (room for the catnip
    // plant at the far left) and a 1.45 right margin: 1.65 + 1.45 = 3.1,
    // and 8 cats leave 7 gaps
    (2 * halfW - 3.1) / 7.0 => float gap;
    for( 0 => int i; i < 8; i++ )
    {
        cats[i].place( -halfW + 1.65 + gap * i, world.ledgeY );
        // tiny z stagger so neighbours that overlap never z-fight; higher index
        // draws in front, which the click test in Input.frame relies on
        cats[i].posZ( 0.2 + 0.01 * i );
        cats[i].pos( @(cats[i].homeX, cats[i].baseY, cats[i].posZ()) );
    }
}

// ---- screenshots (P) -----------------------------------------------------------------
// the swapchain can't be read back, so a second OutputPass renders the bloomed
// frame into our own texture, which can be saved as a png.
// owns that capture pass and its texture. the texture has to match the
// framebuffer in pixels, so it is rebuilt whenever the window size changes.
class Shot
{
    OutputPass cap; Texture @ tex; 0 => int n; 0 => int w; 0 => int h;
    // the last few replaced textures stay referenced so one isn't freed while
    // the render thread may still be drawing into it or saving it
    Texture @ old[4]; 0 => int nOld;
    // chain a second output pass after the main one and feed it the bloom
    // result, so the png matches what's on screen (bloom + tonemapping)
    GG.outputPass() --> cap;
    cap.input( GG.bloomPass().colorOutput() );
    // make sure the capture texture matches the current framebuffer size.
    // framebufferSize is in pixels (2x the window size on retina), which is
    // what the texture needs. cheap no-op when nothing changed.
    fun void ensure()
    {
        GWindow.framebufferSize() => vec2 fb;
        if( fb.x $ int == w && fb.y $ int == h ) return;
        fb.x $ int => w; fb.y $ int => h;
        // 0 mips: this texture is only rendered into and saved, never sampled
        TextureDesc d; w => d.width; h => d.height; 0 => d.mips;
        if( tex != null ) tex @=> old[(nOld++) % 4];
        new Texture( d ) @=> tex;
        cap.colorOutput( tex );
    }
    // save the current frame to shots/<name>.png. it waits on frames, so
    // callers spork it instead of blocking their own loop.
    fun void take( string name )
    {
        ensure();
        // the render thread runs a frame behind the chuck side: let a few frames
        // go by so the texture holds the current scene (and a freshly made
        // texture has actually been rendered into) before saving
        repeat( 3 ) GG.nextFrame() => now;
        me.dir() + "shots/" + name + ".png" => string path;
        tex.save( path );
        // the save happens on the render side too; give it a few frames to land
        // before printing that it's done
        repeat( 3 ) GG.nextFrame() => now;
        <<< "[nine lives] screenshot", path >>>;
    }
}
Shot shot;
shot.ensure();

// ---- film mode (main.ck:auto:film): every rendered frame is saved as a png with its
// time stamp, next to a clean wav, so a screen recording can be rebuilt offline
// (macOS screen capture isn't always available; see tools/frames2mp4.swift).
// frames.txt is the index: an "offset" line, then one "path seconds" line per frame.
class Film
{
    0 => int on; 0 => int n; time t0; FileIO log; "" => string dir;
    // begin filming into directory d. the wav recording must already be running,
    // since the offset is measured from mix.recStart.
    fun void start( string d )
    {
        // macOS takes a few frames to apply the window size; never film a half-resized frame
        while( Math.fabs( GG.camera().aspect() - 16.0/9 ) > 0.01 ) GG.nextFrame() => now;
        repeat( 3 ) GG.nextFrame() => now;
        d => dir; 1 => on; now => t0;
        <<< "[nine lives] film size", GWindow.windowSize(), GWindow.framebufferSize() >>>;
        log.open( dir + "frames.txt", FileIO.WRITE );
        // first line: how far into the wav the first frame lands
        log <= "offset " <= ((now - mix.recStart) / second) <= IO.newline();
        spork ~ loop();
    }
    // one png per rendered frame. each frame logs its own chuck time (not
    // n / fps) so a slow save just leaves a gap in the timeline instead of
    // drifting the picture away from the audio.
    fun void loop()
    {
        while( on )
        {
            GG.nextFrame() => now;
            shot.ensure();
            dir + "f" + n + ".png" => string path;
            shot.tex.save( path );
            log <= path <= " " <= ((now - t0) / second) <= IO.newline();
            n++;
        }
    }
    // clearing `on` lets the loop shred fall out on its next frame
    fun void stop() { 0 => on; log.close(); <<< "[nine lives] film frames:", n >>>; }
}
Film film;

// ---- input: everything a hand can do, as commands ------------------------------------
// polled once per frame from the main loop. the gestures (click, drag, hold,
// scroll, keys) are turned into small command functions, and the Autopilot
// calls those same commands, so a scripted take behaves exactly like a hand.
class Input
{
    // pressCat / pressT: which cat the mouse went down on and for how long,
    // which is how a tap (wake / preview) is told apart from a hold (knead)
    -1 => int pressCat; 0.0 => float pressT;
    // drag painting: paintVal is decided by the first cell, lastCell stops one
    // cell from being toggled again on every frame the mouse sits on it
    0 => int painting; 0 => int paintVal; -1 => int lastCell;
    time lastSkyClick;        // for the double-click-the-sky zoomies gesture
    "" => string typed;       // recent letters, for the hidden "meow"
    0 => int takes;           // wav take counter for R
    0 => int placedAny;       // has the first kick been placed (silences the opening hint)
    0.0 => float idle;

    // mouse position in world units. with an ortho camera the depth argument
    // doesn't change x/y, so dropping z gives the point on the stage plane.
    fun vec2 mouseWorld()
    {
        GG.camera().screenCoordToWorldPos( GWindow.mousePos(), 1.0 ) => vec3 w;
        return @(w.x, w.y);
    }

    // --- commands (also used by the Autopilot) ---
    // set track t, step s to value v (0 = off). sleeping cats ignore edits.
    // turning a paw on also plays it once right away so the click is heard.
    fun void setCell( int t, int s, int v )
    {
        seq.tracks[t] @=> Track tr;
        if( !tr.awake ) return;
        v => tr.row[s];
        1.0 => floor.cells[t][s].pop;   // scale pop; Floor eases it back to 0
        if( v > 0 )
        {
            seq.fire( t, v );   // feedback now; the committed note plays on the grid
            if( t == seq.KICK && !placedAny ) { 1 => placedAny; world.setHint( "" ); }
        }
    }
    // raise or lower a lit paw's value by d (pitch, chord shape, accent,
    // depending on the track). clamped to 1..maxVal so scrolling never turns
    // a paw off; that stays a click.
    fun void nudgeCell( int t, int s, int d )
    {
        seq.tracks[t] @=> Track tr;
        if( tr.row[s] == 0 ) return;
        Math.max( 1, Math.min( tr.maxVal, tr.row[s] + d ) ) $ int => tr.row[s];
        seq.fire( t, tr.row[s] );
    }
    // tap on a sleeping cat. the old cat and the meow cat can't be woken by a
    // tap: the old cat is saved for later, the meow cat only answers to typing.
    // waking any cat is life 2.
    fun void wake( int t )
    {
        seq.tracks[t] @=> Track tr;
        if( tr.awake ) return;
        if( t == seq.OLD ) { world.say( "the old cat is asleep. maybe later." ); return; }
        if( t == seq.MEW ) return;
        tr.wake();
        cats[t].bob.v + 3 => cats[t].bob.v;   // kick the bob spring: a little startled hop
        lives.unlock( 2 );
    }
    // laser pointer held at world point p this frame (life 3).
    // dt is added to laserBar, so it counts seconds of laser this bar; the
    // LifeManager divides by the bar length to charge the moon faster.
    fun void laser( vec2 p, float dt )
    {
        if( !night.laserOn ) { 1 => night.laserOn; lives.unlock( 3 ); }
        p => night.laserPos;
        night.laserBar + dt => night.laserBar;
        // screen x -> 0..1 across the window; the mixer maps that exponentially
        // to a filter cutoff (180 Hz at the left edge, 18 kHz at the right)
        mix.laserX( (p.x + halfW) / (2 * halfW) );
    }
    // letting go of the laser: the cats pounce (Cat watches the counter) and
    // the filter snaps fully open
    fun void laserOff()
    {
        if( !night.laserOn ) return;
        0 => night.laserOn; night.pounce++; mix.pounce();
    }
    // holding cat i (life 4 after 0.8 s). held = seconds past the tap threshold.
    // kneading deepens the sidechain duck on every kick: 0.45 at first, +0.3 per
    // second held, capped at 0.95 (the whole mix nearly vanishes on each kick).
    fun void knead( int i, float held, float dt )
    {
        Ease.toward( cats[i].kneadAmt, 1, 10, dt ) => cats[i].kneadAmt;
        Math.min( 0.95, 0.45 + 0.3 * held ) => mix.duckDepth;
        if( held > 0.8 ) lives.unlock( 4 );
    }
    // toggle double-time drums (life 5); the Sequencer reads night.zoomies
    fun void zoomies()
    {
        1 - night.zoomies => night.zoomies;
        lives.unlock( 5 );
        if( night.zoomies ) world.say( "zoomies" );
    }
    // step cat t to its next (d = 1) or previous (d = -1) voice, then play a
    // note so the new sound is heard at once
    fun void voice( int t, int d )
    {
        seq.voiceNames( t ).size() => int n;
        if( n < 2 ) { world.say( "the " + seq.tracks[t].name + " cat only knows one song." ); return; }
        seq.cycleVoice( t, d ) => string name;
        world.say( seq.tracks[t].name + "  ->  " + name );
        cats[t].bob.v + 2 => cats[t].bob.v;
        seq.fire( t, seq.tracks[t].defVal );
    }
    // grow or shrink the phrase by d bars (Sequencer clamps to 1..4)
    fun void length( int d )
    {
        seq.setLength( seq.length + d );
        world.say( "the phrase is " + seq.length + ( seq.length == 1 ? " bar." : " bars." ) );
    }
    // the hidden meow cat (life 6): typing m-e-o-w wakes it and it answers
    fun void meow()
    {
        seq.tracks[seq.MEW].wake();
        lives.unlock( 6 );
        seq.fire( seq.MEW, 5 );
    }

    // --- per-frame polling ---
    // read mouse and keys once per frame and dispatch commands. ChuGL gives
    // edge events (Down / Up, true for one frame) and level state (mouseLeft,
    // true while held); the gestures below are built from both.
    fun void frame( float dt )
    {
        mouseWorld() => vec2 p;
        // floor.pick packs (track, step) into one int as t * 16 + s, -1 = miss
        floor.pick( p ) => int cell;
        if( cell >= 0 ) { cell / 16 => floor.hoverT; cell % 16 => floor.hoverS; }
        else { -1 => floor.hoverT; -1 => floor.hoverS; }
        Ease.toward( world.plantHover, world.onPlant( p ), 10, dt ) => world.plantHover;
        // hovering the counter (bottom-right corner) whispers the next hint
        if( p.x > halfW - 1.0 && p.y < -4.4 ) world.setHint( lives.nextHint() );

        // left button
        if( GWindow.mouseLeftDown() )
        {
            // priority: close the help card, then paws, then the plant, then cats / sky
            if( world.showHelp ) 0 => world.showHelp;
            else if( cell >= 0 )
            {
                // the first cell decides the drag: clicking an empty paw paints
                // paws on, clicking a lit one erases
                cell / 16 => int t; cell % 16 => int s;
                seq.tracks[t].row[s] == 0 => int turnOn;
                turnOn * seq.tracks[t].defVal => paintVal;
                setCell( t, s, paintVal );
                1 => painting; cell => lastCell;
            }
            else if( world.onPlant( p ) ) lives.catnip();
            else
            {
                -1 => pressCat;
                // search front to back (cat 7 is drawn in front), and skip the
                // meow cat while it's still hidden so it can't be found by clicking
                for( 7 => int i; i >= 0; i-- ) if( cats[i].contains( p ) && !(i == seq.MEW && !seq.tracks[i].awake) ) { i => pressCat; break; }
                0 => pressT;
                if( pressCat < 0 && p.y > world.ledgeY && !world.onMoon( p ) )
                {
                    // two sky clicks within 350 ms = zoomies. pushing lastSkyClick
                    // a second into the past means a third quick click starts a new
                    // pair instead of toggling zoomies straight back off
                    if( now - lastSkyClick < 350::ms ) { zoomies(); now - 1::second => lastSkyClick; }
                    else now => lastSkyClick;
                }
            }
        }
        if( GWindow.mouseLeft() )
        {
            if( painting && cell >= 0 && cell != lastCell )
            {
                cell => lastCell;
                cell / 16 => int t; cell % 16 => int s;
                // only flip paws whose on/off state differs from the drag's, so
                // dragging over already-lit paws keeps their custom values
                if( (seq.tracks[t].row[s] > 0) != (paintVal > 0) )
                    setCell( t, s, paintVal > 0 ? seq.tracks[t].defVal : 0 );
            }
            if( pressCat >= 0 )
            {
                pressT + dt => pressT;
                // 0.25 s is the tap / hold boundary
                if( seq.tracks[pressCat].awake && pressT > 0.25 ) knead( pressCat, pressT - 0.25, dt );
            }
        }
        if( GWindow.mouseLeftUp() )
        {
            // released before 0.25 s: a tap. wakes a sleeping cat, previews an awake one
            if( pressCat >= 0 && pressT < 0.25 )
            {
                if( !seq.tracks[pressCat].awake ) wake( pressCat );
                else seq.fire( pressCat, seq.tracks[pressCat].defVal );
            }
            -1 => pressCat; 0 => painting; -1 => lastCell;
        }
        // not holding a cat: kneading relaxes, and the duck eases back to its
        // resting depth of 0.4 slowly (rate 1.5) so the pump fades out instead of snapping
        if( !GWindow.mouseLeft() || pressCat < 0 )
        {
            for( 0 => int i; i < 8; i++ ) Ease.toward( cats[i].kneadAmt, 0, 4, dt ) => cats[i].kneadAmt;
            Ease.toward( mix.duckDepth, 0.4, 1.5, dt ) => mix.duckDepth;
        }
        // right-click clears
        if( GWindow.mouseRightDown() && cell >= 0 ) setCell( cell / 16, cell % 16, 0 );

        // scroll: paw height, or tempo on the moon
        GWindow.scrollY() => float sy;
        // trackpads send tiny fractional scrolls; ignore noise, then reduce any
        // real scroll to one step up or down per frame
        if( Math.fabs( sy ) > 0.01 )
        {
            1 => int d; if( sy < 0 ) -1 => d;
            if( world.onMoon( p ) ) clock.setBpm( clock.bpm + 2 * d );
            else if( cell >= 0 ) nudgeCell( cell / 16, cell % 16, d );
            else
            {
                // scroll on an awake cat: it changes its voice
                for( 0 => int i; i < 8; i++ ) if( cats[i].contains( p ) && seq.tracks[i].awake ) { voice( i, d ); break; }
            }
        }

        // laser pointer: hold L. laserOff only acts on the frame L is released
        if( GWindow.key( GWindow.KEY_L ) ) laser( p, dt );
        else laserOff();

        keys();
    }

    // one-shot key presses this frame. letters also go into a rolling buffer
    // so the hidden word "meow" can be spotted across frames.
    fun void keys()
    {
        GWindow.keysDown() @=> int down[];
        for( 0 => int i; i < down.size(); i++ )
        {
            down[i] => int k;
            // remember letters for "meow". key codes for A..Z are consecutive,
            // so k - KEY_A + 97 is the lowercase ascii code. they're stored as
            // comma-separated numbers since an int is easier to turn into a
            // string than a char here. the last 40 chars (about ten letters) are kept.
            if( k >= GWindow.KEY_A && k <= GWindow.KEY_Z )
            {
                typed + Std.itoa( k - GWindow.KEY_A + 97 ) + "," => typed;
                if( typed.length() > 40 ) typed.substring( typed.length() - 40 ) => typed;
            }
            // m=109 e=101 o=111 w=119
            if( typed.find( "109,101,111,119," ) >= 0 ) { "" => typed; meow(); continue; }
            if( k == GWindow.KEY_SPACE ) 1 - clock.playing => clock.playing;
            else if( k == GWindow.KEY_UP ) clock.setBpm( clock.bpm + 5 );
            else if( k == GWindow.KEY_DOWN ) clock.setBpm( clock.bpm - 5 );
            else if( k == GWindow.KEY_S ) { seq.save( me.dir() + "nine-lives.txt" ); world.say( "saved." ); }
            else if( k == GWindow.KEY_O )
            {
                // don't load in the middle of typing "meow": the o comes right after "me"
                if( typed.find( "109,101,111," ) < 0 && seq.load( me.dir() + "nine-lives.txt" ) ) world.say( "loaded." );
            }
            // the take number only goes up once a take is closed, so the next R writes a new file
            else if( k == GWindow.KEY_R ) { mix.toggleRecord( me.dir(), takes ); if( !mix.recording ) takes++; world.say( mix.recording ? "recording." : "saved the take." ); }
            else if( k == GWindow.KEY_H ) 1 - world.showHelp => world.showHelp;
            else if( k == GWindow.KEY_RIGHTBRACKET ) length( 1 );
            else if( k == GWindow.KEY_LEFTBRACKET ) length( -1 );
            else if( k == GWindow.KEY_F ) toggleFullscreen();
            else if( k == GWindow.KEY_D ) lives.startDawn();
            else if( k == GWindow.KEY_N ) lives.newNight();
            else if( k == GWindow.KEY_TAB ) lives.wakeEveryone();
            // sporked: take() waits several frames, and the frame loop must keep running meanwhile
            else if( k == GWindow.KEY_P ) spork ~ shot.take( "nine-lives-" + Std.itoa( (now / second) $ int ) );
        }
    }

    0 => int full;
    // F key. going back to windowed restores the default 1280x800; the main
    // loop sees the aspect change and calls layout()
    fun void toggleFullscreen()
    {
        1 - full => full;
        if( full ) GWindow.fullscreen(); else GWindow.windowed( 1280, 800 );
    }
}
Input input;

// ---- autopilot: a scripted performance -------------------------------------------------
// the same commands a hand would send, on a timeline. used for the reference
// screenshots and as a backup take; the real video should be played by hand.
// while it runs the main loop skips Input.frame, so the mouse can't interfere.
class Autopilot
{
    time t0;                  // start of the take; at() times are measured from here
    0 => int shots;
    0 => int filming;
    // a graphics shred must keep calling nextFrame, so every wait is frame-based
    // (a plain `d => now` would stall this shred's frame sync and ChuGL would
    // wait on it). hold waits a duration from now.
    fun void hold( dur d ) { now + d => time e; while( now < e ) GG.nextFrame() => now; }
    // wait until an absolute time into the take, so cues never drift no matter
    // how long the steps before them took
    fun void at( float sec ) { t0 + sec::second => time when; while( now < when ) GG.nextFrame() => now; }
    fun void snap( string name ) { if( shots ) spork ~ shot.take( name ); }
    // move the laser from x0 to x1 over secs at height y, with a sine wiggle
    // (±0.6 units, about 1.4 cycles over the sweep) so the cats' heads track it
    fun void sweep( float x0, float x1, float y, float secs )
    {
        now => time s0;
        while( now - s0 < secs::second )
        {
            ((now - s0) / (secs::second)) => float u;   // 0..1 progress
            input.laser( @(x0 + (x1 - x0) * u, y + 0.6 * Math.sin( u * 9 )), GG.dt() );
            GG.nextFrame() => now;
        }
        input.laserOff();
    }
    // hold cat i for secs: the same knead call a held mouse makes each frame
    fun void holdCat( int i, float secs )
    {
        now => time s0;
        while( now - s0 < secs::second ) { input.knead( i, (now - s0) / second, GG.dt() ); GG.nextFrame() => now; }
    }
    // ---- "jingle bells, from scratch" -------------------------------------------
    // James Lord Pierpont, 1857 (public domain). built live on an empty floor to show
    // the controls: tempo on the moon, voices on the cats, values on the paws, phrase length.
    // the tune's 8th notes sit on 16th-note steps, so one bar of paws = two bars
    // of song. that's why the tempo stays slow here (56 up to 74 bpm).
    // wake track t with an empty floor (wake would otherwise fill in its starter groove)
    fun void fresh( int t ) { seq.tracks[t].wake(); seq.tracks[t].clear(); }
    // place a paw the way a hand would: click it on at value 1, then scroll it
    // up one notch every 70 ms until it reaches v, then wait gap seconds
    fun void paw( int t, int s, int v, float gap )
    {
        input.setCell( t, s, 1 );
        for( 1 => int k; k < v; k++ ) { hold( 70::ms ); input.nudgeCell( t, s, 1 ); }
        hold( gap::second );
    }
    // write value v at step s into all 4 bars of the phrase at once
    fun void allBars( int t, int s, int v ) { for( 0 => int b; b < 4; b++ ) v => seq.tracks[t].bars[b][s]; }
    // wait until bar b of the phrase is the one playing (and shown), plus a moment
    fun void waitPage( int b ) { while( seq.page != b ) GG.nextFrame() => now; hold( 120::ms ); }
    // the jingle take: lays out the whole arrangement up front, then turns the
    // knobs on cue (tempo, voices, paw values) and ends at dawn.
    // rec: also write a wav.
    fun void jingle( int rec )
    {
        // the whole band is already up; the film shows the knobs being turned
        2 => harmony.prog; harmony.night();     // progression 2 is the one that fits the tune
        world.buildXmas();
        clock.setBpm( 56 );
        for( 0 => int t; t < 8; t++ ) seq.tracks[t].clear();
        4 => seq.length;
        // the melody, one row per bar of paws. values are scale degrees of F major
        // (absolute mode, set below), 0 = rest
        [ [3,0,3,0,3,0,0,0, 3,0,3,0,3,0,0,0],
          [3,0,5,0,1,0,0,2, 3,0,0,0,0,0,0,0],
          [4,0,4,0,4,0,0,4, 4,0,3,0,3,0,3,3],
          [3,0,2,0,2,0,3,0, 2,0,0,0,5,0,0,0] ] @=> int tune[][];
        for( 0 => int b; b < 4; b++ ) for( 0 => int s; s < 16; s++ ) tune[b][s] => seq.tracks[5].bars[b][s];
        // steps 0, 4, 8, 12 are the beats; s % 8 tells the downbeat half from the backbeat half
        for( 0 => int s; s < 16; 4 +=> s )
        {
            allBars( 0, s, (s % 8 == 0) ? 4 : 3 );          // kick on every beat
            allBars( 2, s, (s % 8 == 4) ? 4 : 0 );          // clap on 2 and 4
            allBars( 3, s, (s % 8 == 0) ? 1 : 5 );          // bass: root, fifth
            allBars( 6, s + 2, 3 );                          // chip arp on the offbeats
        }
        for( 0 => int s; s < 16; 2 +=> s ) allBars( 1, s, (s % 8 == 0) ? 4 : 2 );   // hats on 8ths, accents on 1 and 3
        allBars( 4, 0, 1 ); allBars( 4, 8, 1 );            // chord stabs twice a bar
        // the meow track and both voices it can switch to read values as fixed
        // degrees, so the melody keeps its notes after the voice change at 14.5 s
        1 => seq.tracks[5].absolute; 1 => seq.mew.absolute; 1 => seq.glock.absolute;
        // wake the band directly (not Track.wake, which would load starter grooves);
        // the old cat (7) stays asleep for dawn
        for( 0 => int t; t < 7; t++ ) { 1 => seq.tracks[t].awake; 1.0 => seq.tracks[t].out.gain; }
        // count lives 1 to 6 as found so the counter matches, then clear the
        // toasts those unlocks just queued
        for( 1 => int i; i <= 6; i++ ) lives.unlock( i );
        "" => world.toast.text;
        now => t0;
        // take 99 keeps scripted takes apart from hand-played ones
        if( rec ) mix.toggleRecord( me.dir(), 99 );
        if( filming ) film.start( me.dir() + "film/" );
        at( 0.6 ); world.say( "jingle bells  ·  james lord pierpont, 1857" );
        // tempo on the moon
        at( 5.0 ); world.say( "scroll the moon: tempo" );
        while( clock.bpm < 66 ) { clock.setBpm( clock.bpm + 2 ); hold( 240::ms ); }
        // voices: scroll on a cat
        at( 10.0 ); input.voice( 1, 1 );            // hat -> sleigh bells
        at( 14.5 ); input.voice( 5, 1 );            // meow -> glockenspiel
        at( 19.0 ); input.voice( 6, 1 );            // chip -> music box
        // values: scroll on a paw (chords: stab -> held -> swell)
        at( 23.5 ); world.say( "scroll a paw: stab -> held -> swell" );
        // written straight into the bars (not nudgeCell) so all 4 bars change
        // together; the pops fake the visual feedback a hand edit would give
        for( 0 => int b; b < 4; b++ ) { 2 => seq.tracks[4].bars[b][0]; 2 => seq.tracks[4].bars[b][8]; }
        1.0 => floor.cells[4][0].pop; 1.0 => floor.cells[4][8].pop;
        at( 25.5 ); for( 0 => int b; b < 4; b++ ) 4 => seq.tracks[4].bars[b][0];
        1.0 => floor.cells[4][0].pop;
        at( 28.0 ); snap( "jingle-01-the-band" );
        // the chorus a few more times, then a little faster
        at( 44.0 ); world.say( "a little faster" );
        while( clock.bpm < 74 ) { clock.setBpm( clock.bpm + 2 ); hold( 200::ms ); }
        at( 47.0 ); snap( "jingle-02-faster" );
        // sunrise: everyone falls asleep, one per bar
        // (from here on waits are in bars, since the tempo has changed)
        at( 60.0 ); lives.startDawn();
        hold( clock.barDur() * 4 ); snap( "jingle-03-dawn" );
        while( night.state < Night.MORNING ) GG.nextFrame() => now;
        hold( clock.barDur() * 1 ); snap( "jingle-04-morning" );
        hold( clock.barDur() * 1 );
        if( filming ) film.stop();
        if( rec ) mix.toggleRecord( me.dir(), 99 );   // second toggle closes the wav
        <<< "[nine lives] jingle done." >>>;
    }

    // the main scripted night: wake the band one cat at a time, use every
    // trick, ride the moon through the break and the drop, end at morning.
    // takeShots: save pngs at each cue. rec: write a wav. set: a saved night
    // from sets/ ("" = the default floor), or "jingle" for the jingle take.
    fun void run( int takeShots, int rec, string set )
    {
        if( set == "jingle" ) { takeShots => shots; jingle( rec ); return; }
        takeShots => shots;
        // a "set" is a saved night (sets/<name>.txt): its rows, tempo and progression.
        // the 1 is rowsOnly: who's awake is left alone, so the cats still wake on cue below
        if( set != "" ) seq.load( me.dir() + "sets/" + set + ".txt", 1 );
        now => t0;
        if( rec ) mix.toggleRecord( me.dir(), 99 );
        if( filming ) film.start( me.dir() + "film/" );
        // act one, on the clock: every cue is seconds from t0
        at( 3.0 ); snap( "01-doors-open" );
        // the kick is placed by hand only if the set left it empty
        seq.tracks[0].count() == 0 => int handKick;
        at( 3.5 ); if( handKick ) input.setCell( 0, 0, 4 ); else seq.fire( 0, 4 );
        at( 5.0 ); if( handKick ) input.setCell( 0, 10, 3 );
        at( 8.0 ); input.wake( 1 );
        at( 11.0 ); input.wake( 2 );
        at( 14.5 ); input.wake( 3 );
        at( 18.0 ); input.wake( 4 );
        // on the default floor, nudge two starter paws to show values changing
        at( 21.0 ); if( set == "" ) { input.nudgeCell( 4, 12, 1 ); input.nudgeCell( 3, 14, 1 ); }
        at( 23.0 ); input.wake( 6 );
        at( 26.0 ); input.meow();
        at( 29.0 ); snap( "02-the-band" );
        // sporked so the laser keeps sweeping while the timeline moves on to the next cues
        at( 31.0 ); spork ~ sweep( -halfW + 1, halfW - 1, 1.5, 8.0 );
        at( 35.0 ); snap( "03-laser-pointer" );
        at( 40.0 ); holdCat( 4, 3.0 );
        // wait for the moon (charge is pushed so the take is a fixed length).
        // 0.97 leaves about one bar of charging with the full band
        at( 43.5 ); Math.max( night.charge, 0.97 ) => night.charge;
        // act two follows the LifeManager's state machine, which only changes on
        // bar lines, so from here the script waits on states and counts in bars
        while( night.state < Night.BREAK ) GG.nextFrame() => now;
        hold( clock.barDur() * 0.5 ); snap( "04-only-eyes" );
        while( night.state < Night.DROP ) GG.nextFrame() => now;
        hold( clock.barDur() * 0.6 ); snap( "05-the-drop" );
        hold( clock.barDur() * 4 ); input.zoomies();
        hold( clock.barDur() * 2 ); input.zoomies();   // second call toggles them back off
        hold( clock.barDur() * 1 ); lives.catnip();
        hold( clock.barDur() * 1.5 ); snap( "06-catnip" );
        while( night.state < Night.DAWN ) GG.nextFrame() => now;
        hold( clock.barDur() * 6 ); snap( "07-dawn" );
        while( night.state < Night.MORNING ) GG.nextFrame() => now;
        hold( clock.barDur() * 1 ); snap( "08-good-morning" );
        hold( clock.barDur() * 1 );
        if( filming ) film.stop();
        if( rec ) mix.toggleRecord( me.dir(), 99 );
        <<< "[nine lives] autopilot done." >>>;
    }
}

// ---- go ---------------------------------------------------------------------------------
1 => seq.tracks[seq.KICK].awake;     // life 1: one pair of eyes
lives.unlock( 1 );
world.say( "" );                     // clear the "1/9" toast that unlock just raised
world.title.text( "nine lives   ·   h for help" );
layout();
// the three timing shreds: the clock ticks, the sequencer plays on each tick,
// and the life manager advances the night on each bar line. all run on audio
// time, independent of the frame rate.
spork ~ clock.run();
spork ~ seq.run();
spork ~ lives.run();

// args after main.ck: "auto", "shots", "rec", "film" are flags; anything else
// is taken as the set name. film implies rec, since frames sync to the wav.
0 => int auto; 0 => int autoShots; 0 => int autoRec; 0 => int autoFilm; "" => string autoSet;
for( 0 => int i; i < me.args(); i++ )
{
    if( me.arg( i ) == "auto" ) 1 => auto;
    if( me.arg( i ) == "shots" ) 1 => autoShots;
    if( me.arg( i ) == "rec" ) 1 => autoRec;
    if( me.arg( i ) == "film" ) { 1 => autoFilm; 1 => autoRec; }
    if( me.arg( i ) != "auto" && me.arg( i ) != "shots" && me.arg( i ) != "rec" && me.arg( i ) != "film" ) me.arg( i ) => autoSet;
}
Autopilot pilot;
autoFilm => pilot.filming;
if( auto ) spork ~ pilot.run( autoShots, autoRec, autoSet );

// the frame loop: input in, everything else updates itself (GGen.update)
// this is graphics time: one pass per rendered frame, using dt in seconds.
// sound never waits on it; the shreds above keep the beat.
GG.camera().aspect() => float lastAspect;
0.0 => float since;                  // seconds since launch, for the opening hint
while( true )
{
    GG.nextFrame() => now;
    GG.dt() => float dt;
    since + dt => since;
    // re-layout only when the aspect actually moved (resize / fullscreen)
    if( Math.fabs( GG.camera().aspect() - lastAspect ) > 0.001 ) { GG.camera().aspect() => lastAspect; layout(); }
    if( !auto ) input.frame( dt );
    world.counter.text( lives.count() + "/9" );
    // envelope-driven glow: the chord and bell instruments' envelope levels
    // (0..1) light the christmas tree in the jingle set, so the light follows the actual sound
    seq.chords.level() => world.chordGlow; seq.tracks[5].inst.level() => world.bellGlow;
    if( seq.length > 1 ) "   bar " + (seq.page + 1) + "/" + seq.length => world.extra; else "" => world.extra;
    // first hint after 2.5 s if no kick has been placed yet. the 0.1 s window
    // catches a few frames; setting the same hint again just restarts its timer
    if( since > 2.5 && since < 2.6 && !input.placedAny ) world.setHint( lives.hints[0] );
}
