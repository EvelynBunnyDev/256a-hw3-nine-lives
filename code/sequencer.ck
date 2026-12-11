//-----------------------------------------------------------------------------
// name: sequencer.ck
// desc: Night     — shared, mostly read-only state that audio and graphics
//                   both look at (which act of the night we're in, laser,
//                   kneading, catnip...). audio and graphics never call each
//                   other; they only meet here and in Track.
//       Track     — one cat's row: 16 cells, each 0 (rest) or a value
//                   (velocity for drums, scale degree for pitched cats,
//                   voicing for the chord cat). owns the instrument + a gain.
//       Sequencer — waits on Clock.tick and plays whatever is lit. also
//                   saves / loads the whole night to a plain text file.
//
// file format (nine-lives.txt) — one line per track, human-editable:
//     # nine lives v1
//     bpm 150
//     prog 0
//     kick 4 0 0 0 0 0 0 0 0 0 3 0 0 0 0 0
//     ...
//     awake 1 1 1 0 1 0 0 0
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------
@import "clock.ck"
@import "instruments.ck"
@import "mixer.ck"

public class Night
{
    // acts of the night
    0 => static int NIGHT;    // building
    1 => static int BREAK;    // one bar of silence, only eyes
    2 => static int DROP;
    3 => static int DAWN;
    4 => static int MORNING;  // everyone asleep, purr only

    0 => int state;
    0.0 => float charge;      // the moon, 0..1
    0 => int laserOn;
    vec2 laserPos;
    0.0 => float laserBar;    // how much laser happened this bar (charge bonus)
    0 => int zoomies;         // drums at double time
    0 => int catnip;          // bars of catnip left
    0 => int pounce;          // incremented on every pounce (cats watch it)
    0 => int dropBar;
    0 => int dawnBar;
    time actStart;            // when the current act began
}

public class Track
{
    "" => string name;
    int bars[4][16];          // up to a 4-bar phrase
    bars[0] @=> int row[];    // the bar being played (and shown, and edited)
    0 => int absolute;        // melody mode: values are degrees of F major
    4 => int maxVal;          // largest cell value
    1 => int defVal;          // value a fresh paw gets
    0 => int isDrum;          // drums follow zoomies
    0 => int awake;
    0 => int asleep;          // fell asleep at dawn (graphics: curl up)
    Instrument @ inst;
    Gain out;
    0.2 => float rev;         // reverb send
    int starter[16];          // the groove it brings when it wakes up
    // written by audio, read by graphics
    -1 => int lastStep;
    0 => int hits;
    time lastHit;
    int cellHits[16];         // per-cell flash counters

    fun int count() { 0 => int c; for( 0 => int i; i < 16; i++ ) if( row[i] ) c++; return c; }
    fun int total() { 0 => int c; for( 0 => int b; b < 4; b++ ) for( 0 => int i; i < 16; i++ ) if( bars[b][i] ) c++; return c; }
    fun void clear() { for( 0 => int b; b < 4; b++ ) for( 0 => int i; i < 16; i++ ) 0 => bars[b][i]; }
    fun void wake()
    {
        if( awake ) return;
        1 => awake; 0 => asleep;
        if( total() == 0 ) for( 0 => int b; b < 4; b++ ) for( 0 => int i; i < 16; i++ ) starter[i] => bars[b][i];
        1.0 => out.gain;
    }
}

public class Sequencer
{
    8 => int N;
    Track tracks[N];
    Clock @ clock;
    Harmony @ harmony;
    Mixer @ mix;
    Night @ night;
    0 => int KICK; 1 => int HAT; 2 => int CLAP; 3 => int BASS;
    4 => int CHORDS; 5 => int MEW; 6 => int CHIP; 7 => int OLD;

    Kick kick; Hat hat; Clap clap; Bass bass; SuperSaw chords; Mew mew; Chip chip; Rhodes rhodes;
    // alternate voices a cat can switch to (scroll on the cat)
    Sleigh sleigh; Bell glock; Bell musicbox;
    int voice[8];
    1 => int length;          // phrase length in bars (1..4), [ and ] change it
    0 => int page;            // which bar of the phrase is playing

    fun void setup( Clock c, Harmony h, Mixer m, Night n )
    {
        c @=> clock; h @=> harmony; m @=> mix; n @=> night;
        harmony.night();
        [ "kick", "hat", "clap", "bass", "chords", "mew", "chip", "old" ] @=> string names[];
        [ kick $ Instrument, hat, clap, bass, chords, mew, chip, rhodes ] @=> Instrument insts[];
        [ 4, 4, 4, 8, 4, 8, 4, 8 ] @=> int maxv[];
        [ 4, 3, 4, 1, 1, 5, 1, 3 ] @=> int defv[];
        [ 0.0, 0.05, 0.35, 0.05, 0.3, 0.4, 0.25, 0.45 ] @=> float revs[];
        for( 0 => int i; i < N; i++ )
        {
            names[i] => tracks[i].name;
            insts[i] @=> tracks[i].inst;
            maxv[i] => tracks[i].maxVal;
            defv[i] => tracks[i].defVal;
            revs[i] => tracks[i].rev;
            (i <= CLAP) => tracks[i].isDrum;
            insts[i] => tracks[i].out;
            if( i <= CLAP ) tracks[i].out => mix.drums;
            else tracks[i].out => mix.melodic;
            tracks[i].out => Gain send => mix.revSend; revs[i] => send.gain;
        }
        // per-instrument levels (by ear)
        kick.gain( 0.9 ); hat.gain( 0.6 ); clap.gain( 0.55 ); bass.gain( 0.55 );
        chords.gain( 0.42 ); mew.gain( 0.42 ); chip.gain( 0.32 ); rhodes.gain( 0.6 );
        sleigh.gain( 0.55 ); glock.gain( 0.5 ); musicbox.gain( 0.45 ); 89 => musicbox.tonic; 500 => musicbox.decayMs;

        // starter grooves (half-time future bass at 150: kick 1, clap on 3)
        [4,0,0,0, 0,0,0,0, 0,0,3,0, 0,0,0,0] @=> int k[];
        [1,0,3,0, 1,0,3,1, 1,0,3,0, 1,0,4,0] @=> int ht[];
        [0,0,0,0, 0,0,0,0, 4,0,0,0, 0,0,0,0] @=> int cl[];
        [1,0,0,0, 0,0,1,0, 0,0,8,0, 0,0,5,0] @=> int bs[];
        [2,0,0,1, 0,0,1,0, 0,0,1,0, 3,0,0,0] @=> int ch[];
        [5,0,0,3, 0,0,5,0, 8,0,7,0, 5,0,3,0] @=> int mw[];
        [0,0,1,0, 0,0,3,0, 0,0,1,0, 0,0,4,0] @=> int cp[];
        [1,0,0,5, 0,0,3,0, 8,0,0,5, 0,0,3,0] @=> int od[];
        [k, ht, cl, bs, ch, mw, cp, od] @=> int st[][];
        for( 0 => int i; i < N; i++ ) for( 0 => int j; j < 16; j++ ) st[i][j] => tracks[i].starter[j];
    }

    // ---- voices ---------------------------------------------------------------
    fun string[] voiceNames( int t )
    {
        if( t == HAT ) return [ "hat", "sleigh bells" ];
        if( t == MEW ) return [ "meow", "glockenspiel" ];
        if( t == CHIP ) return [ "chip", "music box" ];
        string one[1]; tracks[t].name => one[0];
        return one;
    }
    fun Instrument voiceInst( int t, int k )
    {
        if( t == HAT ) { if( k == 1 ) return sleigh; return hat; }
        if( t == MEW ) { if( k == 1 ) return glock; return mew; }
        if( t == CHIP ) { if( k == 1 ) return musicbox; return chip; }
        return tracks[t].inst;
    }
    fun string setVoice( int t, int k )
    {
        voiceNames( t ) @=> string names[];
        ((k % names.size()) + names.size()) % names.size() => k;
        tracks[t] @=> Track tr;
        voiceInst( t, k ) @=> Instrument next;
        if( next != tr.inst ) { tr.inst =< tr.out; next => tr.out; next @=> tr.inst; }
        tr.absolute => next.absolute;
        k => voice[t];
        return names[k];
    }
    fun string cycleVoice( int t, int d ) { return setVoice( t, voice[t] + d ); }

    // ---- phrase length -----------------------------------------------------------
    fun void setLength( int n )
    {
        Math.max( 1, Math.min( 4, n ) ) $ int => n;
        // new bars start as a copy of the last one, so nothing goes silent
        for( 0 => int t; t < N; t++ ) for( length => int b; b < n; b++ ) for( 0 => int i; i < 16; i++ )
            tracks[t].bars[length - 1][i] => tracks[t].bars[b][i];
        n => length;
    }

    // play one cell right now (also used for click previews)
    fun void fire( int t, int v )
    {
        tracks[t] @=> Track tr;
        harmony.chordAt( clock.bar ) => int c;
        spork ~ tr.inst.play( v, harmony, c, clock.subDur() * 2 );
        if( t == KICK ) spork ~ mix.duck();
    }

    // the sequencer shred
    fun void run()
    {
        while( true )
        {
            clock.tick => now;
            clock.sub => int sub;
            // each bar of the phrase in turn; graphics and edits follow the playing bar
            if( sub == 0 )
            {
                clock.bar % length => page;
                for( 0 => int t; t < N; t++ ) tracks[t].bars[page] @=> tracks[t].row;
            }
            for( 0 => int t; t < N; t++ )
            {
                tracks[t] @=> Track tr;
                if( !tr.awake ) continue;
                -1 => int s;
                if( tr.isDrum && night.zoomies ) sub % 16 => s;   // double time
                else if( sub % 2 == 0 ) sub / 2 => s;
                if( s < 0 ) continue;
                s => tr.lastStep;
                tr.row[s] => int v;
                if( v == 0 ) continue;
                tr.hits++; tr.cellHits[s]++; now => tr.lastHit;
                // the break: eyes keep the beat, nobody makes a sound
                if( night.state == Night.BREAK ) continue;
                if( night.state == Night.MORNING ) continue;
                fire( t, v );
            }
        }
    }

    // ---- save / load ---------------------------------------------------------
    fun void save( string path )
    {
        FileIO f;
        if( !f.open( path, FileIO.WRITE ) ) { <<< "[nine lives] can't write", path >>>; return; }
        f <= "# nine lives v1 — one row per cat, 16 steps, 0 = rest" <= IO.newline();
        f <= "bpm " <= clock.bpm <= IO.newline();
        f <= "prog " <= harmony.prog <= IO.newline();
        f <= "length " <= length <= IO.newline();
        for( 0 => int t; t < N; t++ ) if( voice[t] ) f <= "voice " <= tracks[t].name <= " " <= voice[t] <= IO.newline();
        for( 0 => int t; t < N; t++ ) if( tracks[t].absolute ) f <= "absolute " <= tracks[t].name <= IO.newline();
        for( 0 => int t; t < N; t++ )
        {
            f <= tracks[t].name;
            for( 0 => int b; b < length; b++ ) for( 0 => int i; i < 16; i++ ) f <= " " <= tracks[t].bars[b][i];
            f <= IO.newline();
        }
        f <= "awake";
        for( 0 => int t; t < N; t++ ) f <= " " <= tracks[t].awake;
        f <= IO.newline();
        f.close();
        <<< "[nine lives] saved", path >>>;
    }

    fun int load( string path ) { return load( path, 0 ); }
    // rowsOnly: take patterns + tempo + progression, but leave who's awake alone
    fun int load( string path, int rowsOnly )
    {
        FileIO f;
        if( !f.open( path, FileIO.READ ) ) { <<< "[nine lives] nothing saved yet at", path >>>; return 0; }
        while( f.more() )
        {
            f.readLine() => string line;
            if( line.length() == 0 || line.charAt( 0 ) == '#' ) continue;
            StringTokenizer tok; tok.set( line );
            tok.next() => string key;
            if( key == "bpm" ) { clock.setBpm( Std.atof( tok.next() ) ); continue; }
            if( key == "prog" ) { Std.atoi( tok.next() ) => harmony.prog; if( night.state < Night.DAWN ) harmony.night(); continue; }
            if( key == "length" ) { Std.atoi( tok.next() ) => int n; for( 0 => int t; t < N; t++ ) tracks[t].clear(); Math.max( 1, Math.min( 4, n ) ) $ int => length; continue; }
            if( key == "voice" || key == "absolute" )
            {
                tok.next() => string who;
                for( 0 => int t; t < N; t++ ) if( tracks[t].name == who )
                {
                    if( key == "absolute" ) { 1 => tracks[t].absolute; 1 => tracks[t].inst.absolute; }
                    else setVoice( t, Std.atoi( tok.next() ) );
                }
                continue;
            }
            if( key == "awake" )
            {
                if( rowsOnly ) continue;
                for( 0 => int t; t < N && tok.more(); t++ )
                    if( Std.atoi( tok.next() ) ) 1 => tracks[t].awake;
                continue;
            }
            for( 0 => int t; t < N; t++ )
            {
                if( tracks[t].name != key ) continue;
                tracks[t].clear();
                for( 0 => int i; i < 64 && tok.more(); i++ )
                    Math.min( tracks[t].maxVal, Std.atoi( tok.next() ) ) $ int => tracks[t].bars[i / 16][i % 16];
            }
        }
        f.close();
        <<< "[nine lives] loaded", path >>>;
        return 1;
    }
}
