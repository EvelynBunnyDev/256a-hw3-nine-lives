//-----------------------------------------------------------------------------
// name: lives.ck
// desc: LifeManager — the nine lives. each life is both a mechanic you
//       discover and a section of the song, so the whole thing has an arc:
//
//         1 doors open      one pair of eyes. click the floor.
//         2 someone's awake closed eyes in the dark wake up when clicked
//         3 laser pointer   hold L. a filter sweep the cats chase
//         4 making biscuits hold a cat. it kneads the sidechain
//         5 zoomies         double-click the sky. drums go double-time
//         6 mew choir       type "meow". a siamese sings
//         7 catnip          the plant on the ledge. one crunchy phrase
//         8 the drop        when the moon is full: one bar of only eyes, then
//         9 dawn            the sky warms, cats fall asleep one by one
//
//       acts change only on bar lines (audio time), never mid-bar.
//       hovering the n/9 counter shows a hint for the next locked life.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------
@import "sequencer.ck"
@import "world.ck"

public class LifeManager
{
    Sequencer @ seq; Night @ night; Clock @ clock; Mixer @ mix; Harmony @ harmony; World @ world;
    int unlocked[9];
    [ "doors open", "someone's awake", "laser pointer", "making biscuits", "zoomies",
      "mew choir", "catnip", "the drop", "dawn" ] @=> string names[];
    [ "click the floor in front of the cat.",
      "some of the dark has eyes. click them.",
      "the kitten keeps glancing at the L key.",
      "cats like to be held. press and hold one.",
      "the sky is clickable. twice, quickly.",
      "someone answers if you type their name. (what does a cat say?)",
      "the plant on the ledge smells interesting.",
      "wake six cats and let the moon fill. the laser helps.",
      "after the drop, wait. (or press d.)" ] @=> string hints[];
    [ 6, 5, 4, 3, 2, 1, 0 ] @=> int sleepOrder[];

    fun void setup( Sequencer s, Night n, Clock c, Mixer m, Harmony h, World w )
    {
        s @=> seq; n @=> night; c @=> clock; m @=> mix; h @=> harmony; w @=> world;
    }

    fun int count() { 0 => int c; for( 0 => int i; i < 9; i++ ) if( unlocked[i] ) c++; return c; }

    fun string nextHint()
    {
        for( 0 => int i; i < 9; i++ ) if( !unlocked[i] ) return hints[i];
        return "all nine. good night.";
    }

    // n is 1-based, like the lives
    fun void unlock( int n )
    {
        if( unlocked[n - 1] ) return;
        1 => unlocked[n - 1];
        world.say( count() + "/9  " + names[n - 1] );
    }

    fun int awakeBand()
    {
        0 => int c;
        for( 0 => int t; t < 7; t++ ) if( seq.tracks[t].awake && !seq.tracks[t].asleep ) c++;
        return c;
    }

    fun void setLush( int on ) { on => seq.chords.lush; on => seq.bass.lush; }

    fun void setWobble( float w )
    {
        w => seq.chords.wobble; w => seq.mew.wobble; w => seq.chip.wobble; w * 0.5 => seq.bass.wobble;
    }

    fun void catnip()
    {
        if( night.catnip > 0 ) return;
        4 => night.catnip;
        mix.catnip( 1 ); setWobble( 0.45 );
        unlock( 7 );
    }

    fun void startDawn()
    {
        if( night.state >= Night.DAWN ) return;
        Night.DAWN => night.state; now => night.actStart; 0 => night.dawnBar;
        harmony.dawn(); setLush( 0 ); 0 => night.zoomies;
        if( night.catnip > 0 ) { 0 => night.catnip; mix.catnip( 0 ); setWobble( 0 ); }
        // everything goes warm and soft: a slow low-pass and the old cat's purr
        2200 => mix.cutTarget;
        spork ~ mix.ramp( mix.purrBus, 0.55, clock.barDur() * 4 );
        seq.tracks[seq.OLD].wake();
        unlock( 9 );
    }

    fun void fallAsleep( Track tr )
    {
        if( !tr.awake ) return;
        1 => tr.asleep;
        mix.ramp( tr.out, 0.0, clock.barDur() );
        0 => tr.awake;
    }

    // TAB — the grader shortcut: everyone up, every mechanic unlocked
    fun void wakeEveryone()
    {
        for( 0 => int t; t < 7; t++ ) seq.tracks[t].wake();
        for( 1 => int i; i <= 7; i++ ) unlock( i );
        Math.max( night.charge, 0.85 ) => night.charge;
        world.say( "everyone's up. the moon is almost full." );
    }

    // N — a new night (keeps your patterns)
    fun void newNight()
    {
        Night.NIGHT => night.state; 0 => night.charge; 0 => night.zoomies; 0 => night.catnip;
        harmony.night(); setLush( 0 ); 0 => seq.mew.jaw; setWobble( 0 ); mix.catnip( 0 ); mix.pounce();
        spork ~ mix.ramp( mix.purrBus, 0.0, 2::second );
        for( 0 => int t; t < 8; t++ )
        {
            seq.tracks[t] @=> Track tr;
            0 => tr.asleep; 0 => tr.awake; 1.0 => tr.out.gain;
        }
        1 => seq.tracks[seq.KICK].awake;
        world.say( "another night." );
    }

    // the act machine — runs in audio time, on bar lines
    fun void run()
    {
        while( true )
        {
            clock.barEvent => now;
            // catnip lasts one 4-bar phrase
            if( night.catnip > 0 )
            {
                night.catnip--;
                if( night.catnip == 0 ) { mix.catnip( 0 ); setWobble( 0 ); }
            }
            if( night.state == Night.NIGHT )
            {
                awakeBand() => int band;
                if( band >= 6 )
                {
                    // the moon fills with the band, faster while the laser is on
                    Math.min( 1, night.laserBar / (clock.barDur() / second) ) => float laser;
                    night.charge + 0.006 * band + 0.05 * laser => night.charge;
                }
                0 => night.laserBar;
                if( night.charge >= 1 )
                {
                    1 => night.charge;
                    Night.BREAK => night.state; now => night.actStart;
                    world.say( "..." );
                }
            }
            else if( night.state == Night.BREAK )
            {
                Night.DROP => night.state; now => night.actStart; 0 => night.dropBar;
                setLush( 1 );
                1.0 => world.flash;
                mix.pounce();
                unlock( 8 );
            }
            else if( night.state == Night.DROP )
            {
                night.dropBar++;
                if( night.dropBar >= 16 ) startDawn();
            }
            else if( night.state == Night.DAWN )
            {
                night.dawnBar++;
                night.dawnBar - 2 => int k;
                // one cat falls asleep each bar, the drums last
                if( k >= 0 && k < 7 ) spork ~ fallAsleep( seq.tracks[sleepOrder[k]] );
                if( k == 7 ) spork ~ fallAsleep( seq.tracks[seq.OLD] );
                if( k == 8 )
                {
                    Night.MORNING => night.state; world.say( "9/9  good morning." );
                    spork ~ mix.ramp( mix.purrBus, 0.0, clock.barDur() * 4 );
                    world.setHint( "n  for another night." );
                }
            }
        }
    }
}
