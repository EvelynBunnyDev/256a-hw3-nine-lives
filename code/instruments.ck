//-----------------------------------------------------------------------------
// name: instruments.ck
// desc: the cats' voices. every sound is synthesized (no samples).
//       Harmony   — key of F, a 4-bar future-bass progression, and a mapping
//                   from "paw height" (scale degree) to a MIDI note that is
//                   always diatonic to the chord underneath. you can't play a
//                   wrong note, only a less interesting one.
//       Instrument — base Chugraph. .env is the amp envelope; the cat's eyes
//                   read env.value() so the glow decays exactly with the sound.
//       Kick Hat Clap Bass SuperSaw Mew Chip Rhodes Purr — one per cat.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------

@import "util.ck"

// harmony ---------------------------------------------------------------------
public class Harmony
{
    // F major and F minor (minor is for the borrowed iv at dawn)
    [0, 2, 4, 5, 7, 9, 11] @=> int MAJ[];
    [0, 2, 3, 5, 7, 8, 10] @=> int MIN[];
    65 => int F4;

    // 4 chords per phrase: root as a scale index + which scale
    int root[4];
    int minor[4];
    "" => string names;

    // the night: IVmaj9 – V9 – iii9 – vi9  (Bb – C – Am – Dm), all add9 stacks
    0 => int prog;      // 0 = the nine lives set, 1 = the second set, 2 = carols (I I IV V)
    fun void night()
    {
        if( prog == 2 )   // F – F – Bb – C: plain, so a written melody sits on top
        {
            0 => root[0]; 0 => root[1]; 3 => root[2]; 4 => root[3];
            for( 0 => int i; i < 4; i++ ) 0 => minor[i];
            "F  F  Bb  C" => names;
            return;
        }
        if( prog == 1 )   // vi9 – IVmaj9 – Imaj9 – V9  (Dm – Bb – F – C)
        {
            5 => root[0]; 3 => root[1]; 0 => root[2]; 4 => root[3];
            for( 0 => int i; i < 4; i++ ) 0 => minor[i];
            "Dm9  Bbmaj9  Fmaj9  C9" => names;
            return;
        }
        3 => root[0]; 4 => root[1]; 2 => root[2]; 5 => root[3];
        for( 0 => int i; i < 4; i++ ) 0 => minor[i];
        "Bbmaj9  C9  Am9  Dm9" => names;
    }
    // dawn: Imaj7 – IVmaj7 – iv (borrowed, the wistful one) – I
    fun void dawn()
    {
        if( prog == 2 ) { 0 => root[0]; 3 => root[1]; 0 => root[2]; 4 => root[3]; for( 0 => int i; i < 4; i++ ) 0 => minor[i]; "F  Bb  F  C" => names; return; }
        0 => root[0]; 3 => root[1]; 3 => root[2]; 0 => root[3];
        0 => minor[0]; 0 => minor[1]; 1 => minor[2]; 0 => minor[3];
        "Fmaj7  Bbmaj7  Bbm6  F" => names;
    }

    fun int chordAt( int bar ) { return bar % 4; }
    // absolute mode: degree d of F major, ignoring the chord (for written melodies)
    fun int absNote( int d, int tonic ) { Math.max( 0, d - 1 ) $ int => int k; return tonic + MAJ[k % 7] + 12 * (k / 7); }

    // k-th note of the chord's scale, counted from F at octave base `tonic`
    fun int scaleNote( int chord, int k, int tonic )
    {
        if( k < 0 ) 0 => k;
        MAJ @=> int s[];
        if( minor[chord] ) MIN @=> s;
        return tonic + s[k % 7] + 12 * (k / 7);
    }
    // degree d (1 = chord root) above the chord, in the octave of `tonic`
    fun int note( int chord, int d, int tonic )
    {
        return scaleNote( chord, root[chord] + d - 1, tonic );
    }
    // 5-note stacked-thirds voicing (1 3 5 7 9) around middle C
    fun int voicing( int chord, int i )
    {
        return scaleNote( chord, root[chord] + 2 * i, 53 );
    }
}

// base class --------------------------------------------------------------------
public class Instrument extends Chugraph
{
    ADSR env;           // amp envelope (also the light source for the eyes)
    0.0 => float wobble;// catnip: pitch wobble depth in semitones
    0 => int lush;      // the drop: open filters, wider voicings
    // mouth shape for singers (graphics read these): jaw = how open, lips = how spread
    0.0 => float jaw;
    0.5 => float lips;
    0 => int absolute;  // 1: values are degrees of F major, not of the chord

    // v = cell value (velocity or degree), chord = current chord index
    fun void play( int v, Harmony h, int chord, dur stepLen ) { }
    // 0..1 how loud am i right now (graphics read this)
    fun float level() { return env.value(); }
    // semitone wobble shared by melodic voices while catnip is on
    fun float wob( time t0 )
    {
        if( wobble <= 0 ) return 0.0;
        return wobble * Math.sin( 2 * pi * 5.5 * ((now - t0) / second) );
    }
}

// kick — big orange tabby. sine with a fast pitch drop + a 2 ms click ------------
public class Kick extends Instrument
{
    SinOsc s => env => outlet;
    Noise n => HPF nh => ADSR click => outlet;
    nh.freq( 3000 ); click.set( 0.5::ms, 3::ms, 0, 1::ms ); n.gain( 0.25 );
    env.set( 1::ms, 260::ms, 0.0, 20::ms );
    0 => int id;

    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        (0.45 + 0.15 * v) => s.gain;
        env.keyOn(); click.keyOn();
        now => time t0;
        // pitch falls 150 -> 45 Hz (exponential, ~14 ms time constant)
        while( now - t0 < 120::ms && id == me_id )
        {
            (now - t0) / 1::ms => float tms;
            45 + 115 * Math.exp( -tms / 14.0 ) => s.freq;
            1::ms => now;
        }
    }
}

// hat — the tiny kitten. noise through a high-pass, v = loudness, 4 = open hat ---
public class Hat extends Instrument
{
    Noise n => HPF f => env => outlet;
    f.freq( 8500 ); f.Q( 0.9 );
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        (0.06 + 0.07 * v) => n.gain;
        if( v >= 4 ) env.set( 1::ms, 170::ms, 0, 30::ms );
        else env.set( 1::ms, (25 + 8 * v)::ms, 0, 10::ms );
        env.keyOn();
    }
}

// clap — the tuxedo. three noise bursts + a short tonal body ---------------------
public class Clap extends Instrument
{
    Noise n => BPF f => env => outlet;
    SinOsc body => ADSR be => outlet;
    f.freq( 1300 ); f.Q( 1.4 ); body.freq( 185 ); body.gain( 0.25 );
    be.set( 1::ms, 40::ms, 0, 10::ms );
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        (0.25 + 0.12 * v) => n.gain;
        env.set( 0.5::ms, 9::ms, 0.25, 5::ms );
        // the "clap" is a few hands landing almost together
        repeat( 3 ) { env.keyOn(); 9::ms => now; env.keyOff(); 1::ms => now; }
        env.set( 0.5::ms, 190::ms, 0, 20::ms );
        env.keyOn(); be.keyOn();
    }
}

// bass — the black cat. saw + square sub, filter envelope, wobble in the drop ---
public class Bass extends Instrument
{
    SawOsc a => LPF f => env => outlet;
    SqrOsc sub => f;
    a.gain( 0.32 ); sub.gain( 0.22 ); f.Q( 2.2 );
    env.set( 4::ms, 120::ms, 0.75, 70::ms );
    0 => int id;
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        Std.mtof( h.note( chord, v, 29 ) ) => float hz;   // F1 octave
        hz => a.freq; hz * 0.5 => sub.freq;
        env.keyOn();
        now => time t0;
        stepLen * 2 => dur len;
        while( now - t0 < len && id == me_id )
        {
            (now - t0) / second => float t;
            float cut;
            if( lush )   // the drop: an 8th-note wobble (LFO on the filter)
                250 + 2600 * (0.5 + 0.5 * Math.cos( 2 * pi * t / (stepLen * 2 / second) )) => cut;
            else
                220 + 2200 * Math.exp( -t / 0.07 ) => cut;
            cut => f.freq;
            Std.mtof( Std.ftom( hz ) + wob( t0 ) ) => a.freq;
            2::ms => now;
        }
        if( id == me_id ) env.keyOff();
    }
}

// one supersaw note: 7 detuned saws ---------------------------------------------
public class SawStack extends Chugraph
{
    7 => int N;
    SawOsc s[N];
    14.0 => float detune;   // cents between neighbours
    for( 0 => int i; i < N; i++ ) { s[i] => outlet; (0.9 / N) => s[i].gain; Math.random2f( 0, 1 ) => s[i].phase; }
    fun void freq( float hz )
    {
        for( 0 => int i; i < N; i++ )
            hz * Math.pow( 2.0, ((i - (N - 1) / 2.0) * detune) / 1200.0 ) => s[i].freq;
    }
}

// chords — the white fluffy cat. 5-voice supersaw, through the sidechain pump ----
// v: 1 = stab, 2 = held, 3 = stab an octave up, 4 = slow swell
public class SuperSaw extends Instrument
{
    5 => int V;
    SawStack voice[V];
    LPF f => env => outlet;
    for( 0 => int i; i < V; i++ ) { voice[i] => f; 0.16 => voice[i].gain; }
    f.Q( 0.8 );
    0 => int id;
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        0 => int oct; if( v == 3 ) 12 => oct;
        int notes[V];
        for( 0 => int i; i < V; i++ ) h.voicing( chord, i ) + oct => notes[i];
        dur hold;
        if( v == 1 || v == 3 ) { env.set( 3::ms, 150::ms, 0.35, 160::ms ); stepLen => hold; }
        else if( v == 2 )      { env.set( 6::ms, 300::ms, 0.7, 260::ms );  stepLen * 3 => hold; }
        else                   { env.set( stepLen * 3, 200::ms, 0.8, 400::ms ); stepLen * 5 => hold; }
        if( lush ) { stepLen * 1.5 => hold; }
        env.keyOn();
        now => time t0;
        while( now - t0 < hold && id == me_id )
        {
            (now - t0) / second => float t;
            wob( t0 ) => float w;
            for( 0 => int i; i < V; i++ ) voice[i].freq( Std.mtof( notes[i] + w ) );
            2600 + 6400 * lush + 2500 * Math.exp( -t / 0.12 ) => f.freq;
            2::ms => now;
        }
        if( id == me_id ) env.keyOff();
    }
}

// mew — the siamese. a sung "meow": saw through two moving formants --------------
// pitch scoops up into the note and falls off at the end, vowel i -> a -> u.
public class Mew extends Instrument
{
    SawOsc src => ResonZ f1 => env => outlet;
    src => ResonZ f2 => env;
    Noise breath => f2; breath.gain( 0.02 );
    f1.Q( 6 ); f2.Q( 9 ); src.gain( 0.55 );
    env.set( 12::ms, 80::ms, 0.7, 90::ms );
    0 => int id;
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        h.note( chord, v, 65 ) => int n;            // F4 octave
        if( absolute ) h.absNote( v, 65 ) => n;
        env.keyOn();
        now => time t0;
        280::ms => dur len;
        while( now - t0 < len && id == me_id )
        {
            (now - t0) / len => float p;            // 0..1 through the meow
            // scoop up 2 semis in the first 15%, fall 3 semis in the last 30%
            0.0 => float bend;
            if( p < 0.15 ) -2.0 * (1 - p / 0.15) => bend;
            else if( p > 0.7 ) -3.0 * ((p - 0.7) / 0.3) * ((p - 0.7) / 0.3) => bend;
            Std.mtof( n + bend + wob( t0 ) ) => src.freq;
            // vowel: i (300/2300) -> a (800/1250) -> u (350/700)
            if( p < 0.4 ) { 300 + 500 * (p / 0.4) => f1.freq; 2300 - 1050 * (p / 0.4) => f2.freq; }
            else          { 800 - 450 * ((p - 0.4) / 0.6) => f1.freq; 1250 - 550 * ((p - 0.4) / 0.6) => f2.freq; }
            if( p > 0.75 ) env.keyOff();
            // the mouth follows the vowel: F1 ~ how far the jaw drops, F2 ~ how wide the lips spread
            Ease.clamp( (f1.freq() - 250) / 550.0, 0, 1 ) => jaw;
            Ease.clamp( (f2.freq() - 650) / 1650.0, 0, 1 ) => lips;
            2::ms => now;
        }
        if( id == me_id ) { 0 => jaw; }
    }
}

// chip — the 8-bit cat (a nod to Worlds). square-wave arpeggio of the chord ------
// v picks the arp shape: 1 up, 2 down, 3 up-down, 4 octave jumps
public class Chip extends Instrument
{
    PulseOsc p => env => outlet;
    p.width( 0.25 ); p.gain( 0.16 );
    env.set( 1::ms, 30::ms, 0.6, 15::ms );
    0 => int id;
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        ++id => int me_id;
        int seq[4];
        if( v == 1 )      [0, 1, 2, 3] @=> seq;
        else if( v == 2 ) [3, 2, 1, 0] @=> seq;
        else if( v == 3 ) [0, 2, 1, 3] @=> seq;
        else              [0, 4, 1, 4] @=> seq;
        now => time t0;
        for( 0 => int i; i < 4 && id == me_id; i++ )
        {
            int n;
            if( seq[i] == 4 ) h.voicing( chord, 0 ) + 24 => n;
            else h.voicing( chord, seq[i] ) + 12 => n;
            Std.mtof( n + 12 + wob( t0 ) ) => p.freq;      // a little blip up...
            env.keyOn();
            3::ms => now;
            Std.mtof( n + wob( t0 ) ) => p.freq;           // ...then the note
            stepLen / 4 - 3::ms => now;
        }
        if( id == me_id ) env.keyOff();
    }
}

// rhodes — the old cat's piano at dawn. 4 STK Rhodey voices, round robin --------
public class Rhodes extends Instrument
{
    4 => int V;
    Rhodey r[V];
    for( 0 => int i; i < V; i++ ) { r[i] => outlet; 0.35 => r[i].gain; }
    // a silent envelope just so the eyes have something real to follow
    Impulse dummy => env => blackhole;
    env.set( 2::ms, 600::ms, 0, 100::ms );
    0 => int next;
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        h.note( chord, v, 53 ) => int n;            // F3 octave
        r[next] @=> Rhodey voice;
        (next + 1) % V => next;
        Std.mtof( n ) => voice.freq;
        voice.noteOn( 0.55 );
        env.keyOn();
        stepLen * 3 => now;
        voice.noteOff( 0.5 );
    }
}

// purr — not stepped. low noise, amplitude-modulated at ~24 Hz (a real purr is
// 25–150 Hz; we sit at the slow, sleepy end). faded in by the mixer at dawn.
public class Purr extends Chugraph
{
    Noise n => LPF f => Gain am => outlet;
    SinOsc lfo => Gain shape => am;
    Step dc => shape;
    am.op( 3 );                 // multiply: noise * (0.5 + 0.5 sin)
    f.freq( 160 ); f.Q( 1.5 ); n.gain( 0.9 );
    lfo.freq( 24 ); lfo.gain( 0.5 ); dc.next( 0.5 );
    // slow breathing on top: purrs come in breaths
    fun void breathe()
    {
        while( true )
        {
            for( 0 => int i; i < 200; i++ )
            {
                0.6 + 0.4 * Math.sin( pi * i / 200.0 ) => n.gain;
                10::ms => now;
            }
        }
    }
    spork ~ breathe();
}

// bell — a glockenspiel / music box: four inharmonic sine partials (1, 2.76, 5.4, 8.93 —
// the ratios of a struck bar), each decaying faster the higher it is. no samples.
public class Bell extends Instrument
{
    4 => int P;
    SinOsc p[P]; ADSR e[P];
    [1.0, 2.76, 5.40, 8.93] @=> float ratio[];
    [1.0, 0.45, 0.22, 0.10] @=> float amp[];
    Impulse dummy => env => blackhole;      // the eyes follow this
    for( 0 => int i; i < P; i++ ) { p[i] => e[i] => outlet; amp[i] * 0.3 => p[i].gain; }
    77 => int tonic;                        // F5: glockenspiels sound high
    900.0 => float decayMs;
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        int n;
        if( absolute ) h.absNote( v, tonic ) => n; else h.note( chord, v, tonic ) => n;
        Std.mtof( n ) => float hz;
        for( 0 => int i; i < P; i++ )
        {
            hz * ratio[i] => p[i].freq;
            e[i].set( 1::ms, (decayMs / (1 + 1.6 * i))::ms, 0, 50::ms );
            e[i].keyOn();
        }
        env.set( 1::ms, (decayMs * 0.6)::ms, 0, 50::ms ); env.keyOn();
    }
}

// sleigh bells — a fistful of tiny jingles: short high noise bursts, scattered over
// ~40 ms, through a resonant band-pass, with a metallic ring on top. v = how hard.
public class Sleigh extends Instrument
{
    Noise n => BPF f => ADSR burst => outlet;
    SinOsc r1 => ADSR re => outlet; SinOsc r2 => re;
    f.freq( 7200 ); f.Q( 2.5 ); n.gain( 0.5 );
    r1.freq( 5230 ); r2.freq( 7410 ); r1.gain( 0.025 ); r2.gain( 0.02 );
    burst.set( 0.3::ms, 6::ms, 0, 2::ms );
    re.set( 1::ms, 90::ms, 0, 20::ms );
    env.set( 1::ms, 110::ms, 0, 20::ms );
    Impulse dummy => env => blackhole;
    fun void play( int v, Harmony h, int chord, dur stepLen )
    {
        env.keyOn(); re.keyOn();
        (0.25 + 0.18 * v) => burst.gain;
        repeat( 4 + 2 * v )
        {
            Math.random2f( 6500, 8500 ) => f.freq;
            burst.keyOn();
            Math.random2f( 2, 9 )::ms => now;
        }
    }
}
