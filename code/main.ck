//-----------------------------------------------------------------------------
// name: main.ck
// desc: nine lives — a sequencer for cats who rave.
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
if( FILM ) { GWindow.windowed( 640, 360 ); GWindow.sizeLimits( 640, 360, 640, 360, @(16, 9) ); GG.fps( 20 ); }   // 1080p for youtube
else GWindow.windowed( 1280, 800 );
GG.camera().orthographic();
GG.camera().viewSize( 10 );          // world is 10 units tall, x = ±5·aspect
GG.scene().backgroundColor( @(0, 0, 0) );
GG.bloom( true );
GG.bloomPass().threshold( 1.0 );     // only HDR (> 1) things bloom: the eyes
GG.bloomPass().intensity( 0.75 );
GG.bloomPass().radius( 0.85 );

// ---- the system ------------------------------------------------------------------
Clock clock;
Harmony harmony;
Mixer mix;
Night night;
Sequencer seq;
seq.setup( clock, harmony, mix, night );

World world --> GG.scene();
world.setup( night, clock );
seq.kick @=> world.pulse;
Floor floor --> GG.scene();

// the cats: eye color (their light), body, rim (moonlight), size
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
floor.setup( seq, night, clock, eyeCols );

LifeManager lives;
lives.setup( seq, night, clock, mix, harmony, world );

// layout follows the window's aspect ratio
0.0 => float halfW;
fun void layout()
{
    5.0 * GG.camera().aspect() => halfW;
    world.layout( halfW );
    floor.layout( halfW );
    (2 * halfW - 3.1) / 7.0 => float gap;
    for( 0 => int i; i < 8; i++ )
    {
        cats[i].place( -halfW + 1.65 + gap * i, world.ledgeY );
        cats[i].posZ( 0.2 + 0.01 * i );
        cats[i].pos( @(cats[i].homeX, cats[i].baseY, cats[i].posZ()) );
    }
}

// ---- screenshots (P) -----------------------------------------------------------------
// the swapchain can't be read back, so a second OutputPass renders the bloomed
// frame into our own texture, which can be saved as a png.
class Shot
{
    OutputPass cap; Texture @ tex; 0 => int n; 0 => int w; 0 => int h;
    Texture @ old[4]; 0 => int nOld;
    GG.outputPass() --> cap;
    cap.input( GG.bloomPass().colorOutput() );
    fun void ensure()
    {
        GWindow.framebufferSize() => vec2 fb;
        if( fb.x $ int == w && fb.y $ int == h ) return;
        fb.x $ int => w; fb.y $ int => h;
        TextureDesc d; w => d.width; h => d.height; 0 => d.mips;
        if( tex != null ) tex @=> old[(nOld++) % 4];
        new Texture( d ) @=> tex;
        cap.colorOutput( tex );
    }
    fun void take( string name )
    {
        ensure();
        repeat( 3 ) GG.nextFrame() => now;
        me.dir() + "shots/" + name + ".png" => string path;
        tex.save( path );
        repeat( 3 ) GG.nextFrame() => now;
        <<< "[nine lives] screenshot", path >>>;
    }
}
Shot shot;
shot.ensure();

// ---- film mode (main.ck:auto:film): every rendered frame is saved as a png with its
// time stamp, next to a clean wav, so a screen recording can be rebuilt offline
// (macOS screen capture isn't always available; see tools/frames2mp4.swift).
class Film
{
    0 => int on; 0 => int n; time t0; FileIO log; "" => string dir;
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
    fun void stop() { 0 => on; log.close(); <<< "[nine lives] film frames:", n >>>; }
}
Film film;

// ---- input: everything a hand can do, as commands ------------------------------------
class Input
{
    -1 => int pressCat; 0.0 => float pressT;
    0 => int painting; 0 => int paintVal; -1 => int lastCell;
    time lastSkyClick;
    "" => string typed;
    0 => int takes;
    0 => int placedAny;
    0.0 => float idle;

    fun vec2 mouseWorld()
    {
        GG.camera().screenCoordToWorldPos( GWindow.mousePos(), 1.0 ) => vec3 w;
        return @(w.x, w.y);
    }

    // --- commands (also used by the Autopilot) ---
    fun void setCell( int t, int s, int v )
    {
        seq.tracks[t] @=> Track tr;
        if( !tr.awake ) return;
        v => tr.row[s];
        1.0 => floor.cells[t][s].pop;
        if( v > 0 )
        {
            seq.fire( t, v );   // feedback now; the committed note plays on the grid
            if( t == seq.KICK && !placedAny ) { 1 => placedAny; world.setHint( "" ); }
        }
    }
    fun void nudgeCell( int t, int s, int d )
    {
        seq.tracks[t] @=> Track tr;
        if( tr.row[s] == 0 ) return;
        Math.max( 1, Math.min( tr.maxVal, tr.row[s] + d ) ) $ int => tr.row[s];
        seq.fire( t, tr.row[s] );
    }
    fun void wake( int t )
    {
        seq.tracks[t] @=> Track tr;
        if( tr.awake ) return;
        if( t == seq.OLD ) { world.say( "the old cat is asleep. maybe later." ); return; }
        if( t == seq.MEW ) return;
        tr.wake();
        cats[t].bob.v + 3 => cats[t].bob.v;
        lives.unlock( 2 );
    }
    fun void laser( vec2 p, float dt )
    {
        if( !night.laserOn ) { 1 => night.laserOn; lives.unlock( 3 ); }
        p => night.laserPos;
        night.laserBar + dt => night.laserBar;
        mix.laserX( (p.x + halfW) / (2 * halfW) );
    }
    fun void laserOff()
    {
        if( !night.laserOn ) return;
        0 => night.laserOn; night.pounce++; mix.pounce();
    }
    fun void knead( int i, float held, float dt )
    {
        Ease.toward( cats[i].kneadAmt, 1, 10, dt ) => cats[i].kneadAmt;
        Math.min( 0.95, 0.45 + 0.3 * held ) => mix.duckDepth;
        if( held > 0.8 ) lives.unlock( 4 );
    }
    fun void zoomies()
    {
        1 - night.zoomies => night.zoomies;
        lives.unlock( 5 );
        if( night.zoomies ) world.say( "zoomies" );
    }
    fun void voice( int t, int d )
    {
        seq.voiceNames( t ).size() => int n;
        if( n < 2 ) { world.say( "the " + seq.tracks[t].name + " cat only knows one song." ); return; }
        seq.cycleVoice( t, d ) => string name;
        world.say( seq.tracks[t].name + "  ->  " + name );
        cats[t].bob.v + 2 => cats[t].bob.v;
        seq.fire( t, seq.tracks[t].defVal );
    }
    fun void length( int d )
    {
        seq.setLength( seq.length + d );
        world.say( "the phrase is " + seq.length + ( seq.length == 1 ? " bar." : " bars." ) );
    }
    fun void meow()
    {
        seq.tracks[seq.MEW].wake();
        lives.unlock( 6 );
        seq.fire( seq.MEW, 5 );
    }

    // --- per-frame polling ---
    fun void frame( float dt )
    {
        mouseWorld() => vec2 p;
        floor.pick( p ) => int cell;
        if( cell >= 0 ) { cell / 16 => floor.hoverT; cell % 16 => floor.hoverS; }
        else { -1 => floor.hoverT; -1 => floor.hoverS; }
        Ease.toward( world.plantHover, world.onPlant( p ), 10, dt ) => world.plantHover;
        // hovering the counter whispers the next hint
        if( p.x > halfW - 1.0 && p.y < -4.4 ) world.setHint( lives.nextHint() );

        // left button
        if( GWindow.mouseLeftDown() )
        {
            if( world.showHelp ) 0 => world.showHelp;
            else if( cell >= 0 )
            {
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
                for( 7 => int i; i >= 0; i-- ) if( cats[i].contains( p ) && !(i == seq.MEW && !seq.tracks[i].awake) ) { i => pressCat; break; }
                0 => pressT;
                if( pressCat < 0 && p.y > world.ledgeY && !world.onMoon( p ) )
                {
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
                if( (seq.tracks[t].row[s] > 0) != (paintVal > 0) )
                    setCell( t, s, paintVal > 0 ? seq.tracks[t].defVal : 0 );
            }
            if( pressCat >= 0 )
            {
                pressT + dt => pressT;
                if( seq.tracks[pressCat].awake && pressT > 0.25 ) knead( pressCat, pressT - 0.25, dt );
            }
        }
        if( GWindow.mouseLeftUp() )
        {
            if( pressCat >= 0 && pressT < 0.25 )
            {
                if( !seq.tracks[pressCat].awake ) wake( pressCat );
                else seq.fire( pressCat, seq.tracks[pressCat].defVal );
            }
            -1 => pressCat; 0 => painting; -1 => lastCell;
        }
        if( !GWindow.mouseLeft() || pressCat < 0 )
        {
            for( 0 => int i; i < 8; i++ ) Ease.toward( cats[i].kneadAmt, 0, 4, dt ) => cats[i].kneadAmt;
            Ease.toward( mix.duckDepth, 0.4, 1.5, dt ) => mix.duckDepth;
        }
        // right-click clears
        if( GWindow.mouseRightDown() && cell >= 0 ) setCell( cell / 16, cell % 16, 0 );

        // scroll: paw height, or tempo on the moon
        GWindow.scrollY() => float sy;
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

        // laser pointer: hold L
        if( GWindow.key( GWindow.KEY_L ) ) laser( p, dt );
        else laserOff();

        keys();
    }

    fun void keys()
    {
        GWindow.keysDown() @=> int down[];
        for( 0 => int i; i < down.size(); i++ )
        {
            down[i] => int k;
            // remember letters for "meow"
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
                // don't load in the middle of typing "meow"
                if( typed.find( "109,101,111," ) < 0 && seq.load( me.dir() + "nine-lives.txt" ) ) world.say( "loaded." );
            }
            else if( k == GWindow.KEY_R ) { mix.toggleRecord( me.dir(), takes ); if( !mix.recording ) takes++; world.say( mix.recording ? "recording." : "saved the take." ); }
            else if( k == GWindow.KEY_H ) 1 - world.showHelp => world.showHelp;
            else if( k == GWindow.KEY_RIGHTBRACKET ) length( 1 );
            else if( k == GWindow.KEY_LEFTBRACKET ) length( -1 );
            else if( k == GWindow.KEY_F ) toggleFullscreen();
            else if( k == GWindow.KEY_D ) lives.startDawn();
            else if( k == GWindow.KEY_N ) lives.newNight();
            else if( k == GWindow.KEY_TAB ) lives.wakeEveryone();
            else if( k == GWindow.KEY_P ) spork ~ shot.take( "nine-lives-" + Std.itoa( (now / second) $ int ) );
        }
    }

    0 => int full;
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
class Autopilot
{
    time t0;
    0 => int shots;
    0 => int filming;
    // a graphics shred must keep calling nextFrame, so every wait is frame-based
    fun void hold( dur d ) { now + d => time e; while( now < e ) GG.nextFrame() => now; }
    fun void at( float sec ) { t0 + sec::second => time when; while( now < when ) GG.nextFrame() => now; }
    fun void snap( string name ) { if( shots ) spork ~ shot.take( name ); }
    fun void sweep( float x0, float x1, float y, float secs )
    {
        now => time s0;
        while( now - s0 < secs::second )
        {
            ((now - s0) / (secs::second)) => float u;
            input.laser( @(x0 + (x1 - x0) * u, y + 0.6 * Math.sin( u * 9 )), GG.dt() );
            GG.nextFrame() => now;
        }
        input.laserOff();
    }
    fun void holdCat( int i, float secs )
    {
        now => time s0;
        while( now - s0 < secs::second ) { input.knead( i, (now - s0) / second, GG.dt() ); GG.nextFrame() => now; }
    }
    // ---- "jingle bells, from scratch" -------------------------------------------
    // James Lord Pierpont, 1857 (public domain). built live on an empty floor to show
    // the controls: tempo on the moon, voices on the cats, values on the paws, phrase length.
    // at 64 bpm a 16th-note step is the tune's 8th note, so one bar of paws = two bars of song.
    fun void fresh( int t ) { seq.tracks[t].wake(); seq.tracks[t].clear(); }
    fun void paw( int t, int s, int v, float gap )
    {
        input.setCell( t, s, 1 );
        for( 1 => int k; k < v; k++ ) { hold( 70::ms ); input.nudgeCell( t, s, 1 ); }
        hold( gap::second );
    }
    fun void allBars( int t, int s, int v ) { for( 0 => int b; b < 4; b++ ) v => seq.tracks[t].bars[b][s]; }
    fun void waitPage( int b ) { while( seq.page != b ) GG.nextFrame() => now; hold( 120::ms ); }
    fun void jingle( int rec )
    {
        // the whole band is already up; the film shows the knobs being turned
        2 => harmony.prog; harmony.night();
        world.buildXmas();
        clock.setBpm( 56 );
        for( 0 => int t; t < 8; t++ ) seq.tracks[t].clear();
        4 => seq.length;
        [ [3,0,3,0,3,0,0,0, 3,0,3,0,3,0,0,0],
          [3,0,5,0,1,0,0,2, 3,0,0,0,0,0,0,0],
          [4,0,4,0,4,0,0,4, 4,0,3,0,3,0,3,3],
          [3,0,2,0,2,0,3,0, 2,0,0,0,5,0,0,0] ] @=> int tune[][];
        for( 0 => int b; b < 4; b++ ) for( 0 => int s; s < 16; s++ ) tune[b][s] => seq.tracks[5].bars[b][s];
        for( 0 => int s; s < 16; 4 +=> s )
        {
            allBars( 0, s, (s % 8 == 0) ? 4 : 3 );          // kick on every beat
            allBars( 2, s, (s % 8 == 4) ? 4 : 0 );          // clap on 2 and 4
            allBars( 3, s, (s % 8 == 0) ? 1 : 5 );          // bass: root, fifth
            allBars( 6, s + 2, 3 );                          // chip arp on the offbeats
        }
        for( 0 => int s; s < 16; 2 +=> s ) allBars( 1, s, (s % 8 == 0) ? 4 : 2 );
        allBars( 4, 0, 1 ); allBars( 4, 8, 1 );
        1 => seq.tracks[5].absolute; 1 => seq.mew.absolute; 1 => seq.glock.absolute;
        for( 0 => int t; t < 7; t++ ) { 1 => seq.tracks[t].awake; 1.0 => seq.tracks[t].out.gain; }
        for( 1 => int i; i <= 6; i++ ) lives.unlock( i );
        "" => world.toast.text;
        now => t0;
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
        at( 60.0 ); lives.startDawn();
        hold( clock.barDur() * 4 ); snap( "jingle-03-dawn" );
        while( night.state < Night.MORNING ) GG.nextFrame() => now;
        hold( clock.barDur() * 1 ); snap( "jingle-04-morning" );
        hold( clock.barDur() * 1 );
        if( filming ) film.stop();
        if( rec ) mix.toggleRecord( me.dir(), 99 );
        <<< "[nine lives] jingle done." >>>;
    }

    fun void run( int takeShots, int rec, string set )
    {
        if( set == "jingle" ) { takeShots => shots; jingle( rec ); return; }
        takeShots => shots;
        // a "set" is a saved night (sets/<name>.txt): its rows, tempo and progression
        if( set != "" ) seq.load( me.dir() + "sets/" + set + ".txt", 1 );
        now => t0;
        if( rec ) mix.toggleRecord( me.dir(), 99 );
        if( filming ) film.start( me.dir() + "film/" );
        at( 3.0 ); snap( "01-doors-open" );
        // the kick is placed by hand only if the set left it empty
        seq.tracks[0].count() == 0 => int handKick;
        at( 3.5 ); if( handKick ) input.setCell( 0, 0, 4 ); else seq.fire( 0, 4 );
        at( 5.0 ); if( handKick ) input.setCell( 0, 10, 3 );
        at( 8.0 ); input.wake( 1 );
        at( 11.0 ); input.wake( 2 );
        at( 14.5 ); input.wake( 3 );
        at( 18.0 ); input.wake( 4 );
        at( 21.0 ); if( set == "" ) { input.nudgeCell( 4, 12, 1 ); input.nudgeCell( 3, 14, 1 ); }
        at( 23.0 ); input.wake( 6 );
        at( 26.0 ); input.meow();
        at( 29.0 ); snap( "02-the-band" );
        at( 31.0 ); spork ~ sweep( -halfW + 1, halfW - 1, 1.5, 8.0 );
        at( 35.0 ); snap( "03-laser-pointer" );
        at( 40.0 ); holdCat( 4, 3.0 );
        // wait for the moon (charge is pushed so the take is a fixed length)
        at( 43.5 ); Math.max( night.charge, 0.97 ) => night.charge;
        while( night.state < Night.BREAK ) GG.nextFrame() => now;
        hold( clock.barDur() * 0.5 ); snap( "04-only-eyes" );
        while( night.state < Night.DROP ) GG.nextFrame() => now;
        hold( clock.barDur() * 0.6 ); snap( "05-the-drop" );
        hold( clock.barDur() * 4 ); input.zoomies();
        hold( clock.barDur() * 2 ); input.zoomies();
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
world.say( "" );
world.title.text( "nine lives   ·   h for help" );
layout();
spork ~ clock.run();
spork ~ seq.run();
spork ~ lives.run();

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
GG.camera().aspect() => float lastAspect;
0.0 => float since;
while( true )
{
    GG.nextFrame() => now;
    GG.dt() => float dt;
    since + dt => since;
    if( Math.fabs( GG.camera().aspect() - lastAspect ) > 0.001 ) { GG.camera().aspect() => lastAspect; layout(); }
    if( !auto ) input.frame( dt );
    world.counter.text( lives.count() + "/9" );
    seq.chords.level() => world.chordGlow; seq.tracks[5].inst.level() => world.bellGlow;
    if( seq.length > 1 ) "   bar " + (seq.page + 1) + "/" + seq.length => world.extra; else "" => world.extra;
    if( since > 2.5 && since < 2.6 && !input.placedAny ) world.setHint( lives.hints[0] );
}
