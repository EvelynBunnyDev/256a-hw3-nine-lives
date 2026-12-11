//-----------------------------------------------------------------------------
// name: mixer.ck
// desc: Mixer: where the cats' voices meet.
//
//   drums ───────────────────────────┐
//   melodic ──> pump (sidechain) ────┼──> master ──> laser LPF ─┬─> dry ──┐
//   purr ────────────────────────────┘                          └─> crush ┼─> out ──> dac
//   reverb sends ──> NRev ──────────────────────────────────────────────────┘
//
//   pump   : every kick ducks the melodic bus; kneading a cat = deeper duck
//   laser  : master low-pass, cutoff follows the laser dot's x position
//   crush  : Bitcrusher chugin, faded in for the catnip phrase
//   rec    : WvOut tapping the output (R key) for a clean video soundtrack
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------
@import "util.ck"

// the whole signal path after the instruments. the sequencer patches each
// track into drums or melodic (plus its own reverb send); everything the
// player does to the *mix* (pump, laser, catnip, record) lives here.
public class Mixer
{
    Gain drums; Gain melodic; Gain pump; Gain master;
    LPF laser; Gain dry; Bitcrusher crusher; Gain wet; Gain out;
    Gain revSend; NRev rev; Gain purrBus; Purr purr;
    WvOut rec;
    Dyno limiter;             // safety net so the drop never clips

    // drums skip the pump on purpose: only the melodic bus breathes
    // around the kick, so the kick itself stays punchy
    drums => master;
    melodic => pump => master;
    purr => purrBus => master;
    // dry and crushed copies run in parallel; catnip crossfades between them
    master => laser => dry => out;
    laser => crusher => wet => out;
    // reverb joins after the laser filter, so the tail keeps ringing bright
    // even while the player has the filter swept shut
    revSend => rev => out;
    out => limiter => dac;
    limiter.limit();

    // NRev at mix 1.0 = fully wet: it sits on a send bus, the dry signal
    // already reaches out through the main path
    rev.mix( 1.0 ); revSend.gain( 0.22 );
    laser.freq( 18000 ); laser.Q( 0.9 );
    // 5 bits + holding every 6th sample: gritty lo-fi, still recognisable
    crusher.bits( 5 ); crusher.downsample( 6 );
    dry.gain( 1 ); wet.gain( 0 );
    purrBus.gain( 0 );      // silent until dawn fades it in
    master.gain( 0.8 ); out.gain( 0.9 );

    0.4 => float duckDepth;       // 0 = no pump, 0.95 = gasping
    18000.0 => float cutTarget;   // where the laser filter wants to be
    18000.0 => float cut;         // where it is now (filterLoop chases cutTarget)
    0 => int duckId;              // bumped per kick; older duck shreds see it and quit
    0 => int recording;
    time recStart;            // film mode syncs frames to this
    "" => string recName;

    // sidechain pump: called on every kick (sporked by the sequencer).
    // drops the melodic bus to 1 - duckDepth instantly, then lets it back
    // up over 170 ms. at 150 bpm an 8th is 200 ms, so the chords swell back
    // just before the next half-beat: the "breathing" future-bass sound.
    fun void duck()
    {
        // a new kick restarts the duck; this shred checks myId each ms and
        // bows out so two overlapping ducks never fight over pump.gain
        ++duckId => int myId;
        1.0 - duckDepth => float floor;
        now => time t0;
        170::ms => dur len;
        while( now - t0 < len && myId == duckId )
        {
            (now - t0) / len => float p;
            // p^2 stays near the floor for a while, then rises fast,
            // so it reads as a suck-and-swell rather than a plain fade
            floor + (1 - floor) * p * p => pump.gain;   // quadratic release
            1::ms => now;
        }
        if( myId == duckId ) 1.0 => pump.gain;
    }

    // smooths the laser filter so it sweeps instead of zipping.
    // mouse x updates only once per frame; jumping the cutoff that often
    // would click, so this audio-rate shred glides toward cutTarget.
    fun void filterLoop()
    {
        while( true )
        {
            // move in log-frequency so the sweep sounds even
            // (one-pole: 2% of the gap every 2 ms, a time constant of ~100 ms)
            Math.log( cut ) + (Math.log( cutTarget ) - Math.log( cut )) * 0.02 => float lc;
            Math.exp( lc ) => cut;
            cut => laser.freq;
            2::ms => now;
        }
    }
    // sporked from the class body, so the glide starts as soon as a Mixer exists
    spork ~ filterLoop();

    // the laser dot's x (0..1) -> cutoff 180 Hz .. 18 kHz, exponential
    // (100^x spans two decades; equal mouse travel = equal musical interval)
    fun void laserX( float x ) { 180 * Math.pow( 100, Ease.clamp( x, 0, 1 ) ) => cutTarget; }
    // pounce: the filter snaps open. setting cut too skips the glide, so the
    // release lands as one hit
    fun void pounce() { 18000 => cutTarget; 18000 => cut; }

    // ramp a gain linearly to target over len (spork it, it blocks).
    // 5 ms steps are fine enough that the ramp doesn't zipper.
    fun void ramp( Gain g, float target, dur len )
    {
        g.gain() => float start;
        now => time t0;
        while( now - t0 < len )
        {
            start + (target - start) * ((now - t0) / len) => g.gain;
            5::ms => now;
        }
        target => g.gain;
    }

    // catnip: crunchy for one phrase. on = fast 200 ms crossfade to the
    // crusher, off = a slower 600 ms recovery. dry never fully drops (0.25)
    // so the groove still reads under the grit.
    fun void catnip( int on )
    {
        if( on ) { spork ~ ramp( wet, 0.9, 200::ms ); spork ~ ramp( dry, 0.25, 200::ms ); }
        else     { spork ~ ramp( wet, 0.0, 600::ms ); spork ~ ramp( dry, 1.0, 600::ms ); }
    }

    // R key: start / stop a clean wav take next to main.ck.
    // dir = folder to write into, n = take number for the filename.
    fun void toggleRecord( string dir, int n )
    {
        if( !recording )
        {
            dir + "nine-lives-take-" + n + ".wav" => recName;
            // tap after the limiter so the file is exactly what the speakers
            // get. WvOut only writes while something pulls samples through
            // it, hence the blackhole.
            limiter => rec => blackhole;
            recName => rec.wavFilename;
            // recStart lets film mode line rendered frames up with the wav
            1 => recording; now => recStart;
            <<< "[nine lives] recording ->", recName >>>;
        }
        else
        {
            rec.closeFile();
            // unpatch so the closed WvOut stops being pulled every sample
            limiter =< rec;
            0 => recording;
            <<< "[nine lives] saved", recName >>>;
        }
    }
}
