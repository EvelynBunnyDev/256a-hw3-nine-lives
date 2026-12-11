//-----------------------------------------------------------------------------
// name: mixer.ck
// desc: Mixer — where the cats' voices meet.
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

public class Mixer
{
    Gain drums; Gain melodic; Gain pump; Gain master;
    LPF laser; Gain dry; Bitcrusher crusher; Gain wet; Gain out;
    Gain revSend; NRev rev; Gain purrBus; Purr purr;
    WvOut rec;
    Dyno limiter;             // safety net so the drop never clips

    drums => master;
    melodic => pump => master;
    purr => purrBus => master;
    master => laser => dry => out;
    laser => crusher => wet => out;
    revSend => rev => out;
    out => limiter => dac;
    limiter.limit();

    rev.mix( 1.0 ); revSend.gain( 0.22 );
    laser.freq( 18000 ); laser.Q( 0.9 );
    crusher.bits( 5 ); crusher.downsample( 6 );
    dry.gain( 1 ); wet.gain( 0 );
    purrBus.gain( 0 );
    master.gain( 0.8 ); out.gain( 0.9 );

    0.4 => float duckDepth;       // 0 = no pump, 0.95 = gasping
    18000.0 => float cutTarget;   // where the laser filter wants to be
    18000.0 => float cut;
    0 => int duckId;
    0 => int recording;
    time recStart;            // film mode syncs frames to this
    "" => string recName;

    // sidechain pump: called on every kick
    fun void duck()
    {
        ++duckId => int myId;
        1.0 - duckDepth => float floor;
        now => time t0;
        170::ms => dur len;
        while( now - t0 < len && myId == duckId )
        {
            (now - t0) / len => float p;
            floor + (1 - floor) * p * p => pump.gain;   // quadratic release
            1::ms => now;
        }
        if( myId == duckId ) 1.0 => pump.gain;
    }

    // smooths the laser filter so it sweeps instead of zipping
    fun void filterLoop()
    {
        while( true )
        {
            // move in log-frequency so the sweep sounds even
            Math.log( cut ) + (Math.log( cutTarget ) - Math.log( cut )) * 0.02 => float lc;
            Math.exp( lc ) => cut;
            cut => laser.freq;
            2::ms => now;
        }
    }
    spork ~ filterLoop();

    // the laser dot's x (0..1) -> cutoff 180 Hz .. 18 kHz, exponential
    fun void laserX( float x ) { 180 * Math.pow( 100, Ease.clamp( x, 0, 1 ) ) => cutTarget; }
    // pounce: the filter snaps open
    fun void pounce() { 18000 => cutTarget; 18000 => cut; }

    // ramp a gain over a duration (sporked)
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

    // catnip: crunchy for one phrase
    fun void catnip( int on )
    {
        if( on ) { spork ~ ramp( wet, 0.9, 200::ms ); spork ~ ramp( dry, 0.25, 200::ms ); }
        else     { spork ~ ramp( wet, 0.0, 600::ms ); spork ~ ramp( dry, 1.0, 600::ms ); }
    }

    // R key: start / stop a clean wav take next to main.ck
    fun void toggleRecord( string dir, int n )
    {
        if( !recording )
        {
            dir + "nine-lives-take-" + n + ".wav" => recName;
            limiter => rec => blackhole;
            recName => rec.wavFilename;
            1 => recording; now => recStart;
            <<< "[nine lives] recording ->", recName >>>;
        }
        else
        {
            rec.closeFile();
            limiter =< rec;
            0 => recording;
            <<< "[nine lives] saved", recName >>>;
        }
    }
}
