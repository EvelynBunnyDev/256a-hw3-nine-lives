//-----------------------------------------------------------------------------
// name: sequencer.ck
// desc: Night     : shared, mostly read-only state that audio and graphics
//                   both look at (which act of the night we're in, laser,
//                   kneading, catnip...). audio and graphics never call each
//                   other; they only meet here and in Track.
//       Track     : one cat's row: 16 cells, each 0 (rest) or a value
//                   (velocity for drums, scale degree for pitched cats,
//                   voicing for the chord cat). owns the instrument + a gain.
//       Sequencer : waits on Clock.tick and plays whatever is lit. also
//                   saves / loads the whole night to a plain text file.
//
// file format (nine-lives.txt): one line per track, human-editable:
//     # nine lives v1
//     bpm 150
//     prog 0
//     length 1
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

// the shared blackboard. audio shreds (Sequencer, LifeManager) and the frame
// loop (input, cats, floor, world) each write the fields they own and read the
// rest, so neither side ever has to call into the other or wait on it.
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
    0.0 => float laserBar;    // seconds the laser was held this bar (frame dt summed
                              // by input, read and reset by LifeManager on the bar line)
    0 => int zoomies;         // drums at double time
    0 => int catnip;          // bars of catnip left
    0 => int pounce;          // incremented on every pounce. a counter, not a flag:
                              // each cat compares it to the last value it saw, so
                              // no one has to clear it and no pounce is missed
    0 => int dropBar;         // bars since the drop began (dawn comes at 16)
    0 => int dawnBar;         // bars since dawn began (drives who falls asleep)
    time actStart;            // when the current act began
}

// one cat's row of the grid plus its sound. the pattern is plain data so the
// sequencer, the floor, the cats and save/load can all read it directly; the
// hit counters at the bottom are how audio tells graphics "i just played".
public class Track
{
    "" => string name;
    int bars[4][16];          // up to a 4-bar phrase
    bars[0] @=> int row[];    // the bar being played (and shown, and edited). a
                              // reference into bars, not a copy, so a click on the
                              // floor writes straight into the current bar
    0 => int absolute;        // melody mode: values are degrees of F major
    4 => int maxVal;          // largest cell value
    1 => int defVal;          // value a fresh paw gets
    0 => int isDrum;          // drums follow zoomies
    0 => int awake;
    0 => int asleep;          // fell asleep at dawn (graphics: curl up)
    Instrument @ inst;
    Gain out;                 // per-cat fader: wake sets it to 1, falling asleep ramps it to 0
    0.2 => float rev;         // reverb send
    int starter[16];          // the groove it brings when it wakes up
    // written by audio, read by graphics. counters rather than flags: the frame
    // loop runs at its own rate and spots a hit by comparing with the last count
    // it saw, so a hit that lands between two frames is still caught.
    -1 => int lastStep;
    0 => int hits;
    time lastHit;             // audio time of the last hit (eyes decay from it)
    int cellHits[16];         // per-cell flash counters

    // count: lit cells in the bar playing now. total: lit cells across all
    // four bars, used by wake() to tell a fresh cat from one you already wrote.
    // clear: rest every cell of every bar (before a load fills them back in).
    fun int count() { 0 => int c; for( 0 => int i; i < 16; i++ ) if( row[i] ) c++; return c; }
    fun int total() { 0 => int c; for( 0 => int b; b < 4; b++ ) for( 0 => int i; i < 16; i++ ) if( bars[b][i] ) c++; return c; }
    fun void clear() { for( 0 => int b; b < 4; b++ ) for( 0 => int i; i < 16; i++ ) 0 => bars[b][i]; }
    // bring the cat into the band. it only gets its starter groove if every
    // bar is empty, so a pattern you wrote before it fell asleep (or loaded
    // from a file) survives a new night. gain back to 1 undoes fallAsleep's fade.
    fun void wake()
    {
        if( awake ) return;
        1 => awake; 0 => asleep;
        // copy the one-bar starter into all four bars so a longer phrase isn't half silent
        if( total() == 0 ) for( 0 => int b; b < 4; b++ ) for( 0 => int i; i < 16; i++ ) starter[i] => bars[b][i];
        1.0 => out.gain;
    }
}

// owns the eight tracks and their instruments and turns clock ticks into
// notes. it is the only thing that starts notes on the grid; previews from
// clicks also go through fire() so they sound exactly like the grid.
public class Sequencer
{
    8 => int N;
    Track tracks[N];
    Clock @ clock;
    Harmony @ harmony;
    Mixer @ mix;
    Night @ night;
    // track indices, in windowsill order left to right. 0..2 are the drums.
    0 => int KICK; 1 => int HAT; 2 => int CLAP; 3 => int BASS;
    4 => int CHORDS; 5 => int MEW; 6 => int CHIP; 7 => int OLD;

    Kick kick; Hat hat; Clap clap; Bass bass; SuperSaw chords; Mew mew; Chip chip; Rhodes rhodes;
    // alternate voices a cat can switch to (scroll on the cat)
    Sleigh sleigh; Bell glock; Bell musicbox;
    int voice[8];             // which voice each cat is using (0 = its own)
    1 => int length;          // phrase length in bars (1..4), [ and ] change it
    0 => int page;            // which bar of the phrase is playing

    // wire every track to its instrument, its bus and its reverb send, set the
    // levels, and load the starter grooves. per-track settings live in parallel
    // arrays so the whole band reads as one table.
    fun void setup( Clock c, Harmony h, Mixer m, Night n )
    {
        c @=> clock; h @=> harmony; m @=> mix; n @=> night;
        harmony.night();
        [ "kick", "hat", "clap", "bass", "chords", "mew", "chip", "old" ] @=> string names[];
        // chuck types an array literal from its first element, so the kick is cast
        // up to Instrument or the array would be Kick[] and reject the others
        [ kick $ Instrument, hat, clap, bass, chords, mew, chip, rhodes ] @=> Instrument insts[];
        // max value: drums have 4 velocities, chords 4 stab shapes, chip 4 arp
        // patterns; bass, mew and the old cat get 8 scale degrees (root to octave)
        [ 4, 4, 4, 8, 4, 8, 4, 8 ] @=> int maxv[];
        // what a new paw gets: loud kick and clap, the root for bass and chords, a fifth for mew
        [ 4, 3, 4, 1, 1, 5, 1, 3 ] @=> int defv[];
        // reverb send: a dry kick keeps the low end tight; the singers sit further back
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
            // the send taps after the fader, so a cat fading to sleep takes its reverb with it
            tracks[i].out => Gain send => mix.revSend; revs[i] => send.gain;
        }
        // per-instrument levels (by ear)
        kick.gain( 0.9 ); hat.gain( 0.6 ); clap.gain( 0.55 ); bass.gain( 0.55 );
        chords.gain( 0.42 ); mew.gain( 0.42 ); chip.gain( 0.32 ); rhodes.gain( 0.6 );
        sleigh.gain( 0.55 ); glock.gain( 0.5 ); musicbox.gain( 0.45 ); 89 => musicbox.tonic; 500 => musicbox.decayMs;
        // (89 is F6, an octave above the glockenspiel, with a shorter 500 ms ring)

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
    // the names of the voices cat t can scroll through. only hat, mew and chip
    // have alternates; everyone else gets a one-item list with their own name,
    // so callers never need a special case.
    fun string[] voiceNames( int t )
    {
        if( t == HAT ) return [ "hat", "sleigh bells" ];
        if( t == MEW ) return [ "meow", "glockenspiel" ];
        if( t == CHIP ) return [ "chip", "music box" ];
        string one[1]; tracks[t].name => one[0];
        return one;
    }
    // the instrument for voice k of cat t. every voice is built once as a
    // member and kept, so switching is just repatching, never allocation.
    fun Instrument voiceInst( int t, int k )
    {
        if( t == HAT ) { if( k == 1 ) return sleigh; return hat; }
        if( t == MEW ) { if( k == 1 ) return glock; return mew; }
        if( t == CHIP ) { if( k == 1 ) return musicbox; return chip; }
        return tracks[t].inst;
    }
    // switch cat t to voice k (wraps both ways) and return the voice's name for
    // the on-screen message. the old instrument is unpatched from the cat's fader
    // and the new one patched in, so the mix, reverb send and sleep fade carry over.
    fun string setVoice( int t, int k )
    {
        voiceNames( t ) @=> string names[];
        // chuck's % keeps the sign, so scrolling below 0 needs the + size, % size again
        ((k % names.size()) + names.size()) % names.size() => k;
        tracks[t] @=> Track tr;
        voiceInst( t, k ) @=> Instrument next;
        if( next != tr.inst ) { tr.inst =< tr.out; next => tr.out; next @=> tr.inst; }
        // a written melody stays a written melody after the swap
        tr.absolute => next.absolute;
        k => voice[t];
        return names[k];
    }
    // scroll on a cat: d is +1 or -1
    fun string cycleVoice( int t, int d ) { return setVoice( t, voice[t] + d ); }

    // ---- phrase length -----------------------------------------------------------
    // set the phrase to n bars, clamped to 1..4. shrinking only changes `length`;
    // growing always refills the new bars from the current last bar.
    fun void setLength( int n )
    {
        Math.max( 1, Math.min( 4, n ) ) $ int => n;
        // new bars start as a copy of the last one, so nothing goes silent
        for( 0 => int t; t < N; t++ ) for( length => int b; b < n; b++ ) for( 0 => int i; i < 16; i++ )
            tracks[t].bars[length - 1][i] => tracks[t].bars[b][i];
        n => length;
    }

    // play one cell right now (also used for click previews). v is the cell value.
    // the note is sporked so a long envelope never holds up the grid; stepLen is
    // one 16th (two 32nd ticks) so gated voices know how long a step lasts.
    fun void fire( int t, int v )
    {
        tracks[t] @=> Track tr;
        harmony.chordAt( clock.bar ) => int c;
        spork ~ tr.inst.play( v, harmony, c, clock.subDur() * 2 );
        // every kick pumps the melodic bus (the sidechain); kneading sets the depth
        if( t == KICK ) spork ~ mix.duck();
    }

    // the sequencer shred: spork ~ seq.run(). wakes on every 32nd-note tick,
    // which is twice per step, so drums can run at double time during zoomies
    // while everyone else only plays on even ticks.
    fun void run()
    {
        while( true )
        {
            clock.tick => now;
            // the clock broadcasts before it advances sub, so this is the tick that just fired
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
                // double time: one step per tick, so the 16 steps go round twice a bar
                if( tr.isDrum && night.zoomies ) sub % 16 => s;
                else if( sub % 2 == 0 ) sub / 2 => s;
                // odd tick and not a zoomies drum: nothing lands here
                if( s < 0 ) continue;
                s => tr.lastStep;
                tr.row[s] => int v;
                if( v == 0 ) continue;
                // count the hit even when it stays silent below, so eyes and paws still flash
                tr.hits++; tr.cellHits[s]++; now => tr.lastHit;
                // the break: eyes keep the beat, nobody makes a sound
                if( night.state == Night.BREAK ) continue;
                // morning: the grid keeps turning but everyone is asleep (only the purr)
                if( night.state == Night.MORNING ) continue;
                fire( t, v );
            }
        }
    }

    // ---- save / load ---------------------------------------------------------
    // write the whole night to a text file you can read and edit by hand.
    // order matters for load: length comes before the rows (it clears them),
    // and voice / absolute lines are only written when they differ from default.
    fun void save( string path )
    {
        FileIO f;
        if( !f.open( path, FileIO.WRITE ) ) { <<< "[nine lives] can't write", path >>>; return; }
        f <= "# nine lives v1: one row per cat, 16 steps, 0 = rest" <= IO.newline();
        f <= "bpm " <= clock.bpm <= IO.newline();
        f <= "prog " <= harmony.prog <= IO.newline();
        f <= "length " <= length <= IO.newline();
        for( 0 => int t; t < N; t++ ) if( voice[t] ) f <= "voice " <= tracks[t].name <= " " <= voice[t] <= IO.newline();
        for( 0 => int t; t < N; t++ ) if( tracks[t].absolute ) f <= "absolute " <= tracks[t].name <= IO.newline();
        for( 0 => int t; t < N; t++ )
        {
            f <= tracks[t].name;
            // only the bars in the phrase: 16 numbers per bar on one line
            for( 0 => int b; b < length; b++ ) for( 0 => int i; i < 16; i++ ) f <= " " <= tracks[t].bars[b][i];
            f <= IO.newline();
        }
        f <= "awake";
        for( 0 => int t; t < N; t++ ) f <= " " <= tracks[t].awake;
        f <= IO.newline();
        f.close();
        <<< "[nine lives] saved", path >>>;
    }

    // load a full night (O key; S saves). returns 1 on success, 0 if there's no file.
    fun int load( string path ) { return load( path, 0 ); }
    // rowsOnly: take patterns + tempo + progression, but leave who's awake alone
    // (the scripted demo loads a set this way and wakes cats on its own cue).
    // parsing is one keyword per line; any first word that isn't a keyword is
    // matched against the cat names, and unknown lines are skipped, so a hand
    // edit with a typo can't break the load.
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
            // a new progression rebuilds the night chords now, unless dawn already took over
            if( key == "prog" ) { Std.atoi( tok.next() ) => harmony.prog; if( night.state < Night.DAWN ) harmony.night(); continue; }
            // length wipes every bar first, so leftovers from a longer phrase can't play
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
                // only ever wakes cats: a 0 leaves an awake cat awake
                for( 0 => int t; t < N && tok.more(); t++ )
                    if( Std.atoi( tok.next() ) ) 1 => tracks[t].awake;
                continue;
            }
            for( 0 => int t; t < N; t++ )
            {
                if( tracks[t].name != key ) continue;
                tracks[t].clear();
                // up to 4 bars x 16 steps, read in order and folded into bars[i / 16];
                // values are capped at the cat's max so a hand edit stays playable
                for( 0 => int i; i < 64 && tok.more(); i++ )
                    Math.min( tracks[t].maxVal, Std.atoi( tok.next() ) ) $ int => tracks[t].bars[i / 16][i % 16];
            }
        }
        f.close();
        <<< "[nine lives] loaded", path >>>;
        return 1;
    }
}
