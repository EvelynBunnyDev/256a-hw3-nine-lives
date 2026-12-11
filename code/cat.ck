//-----------------------------------------------------------------------------
// name: cat.ck
// desc: Cat — one cat on the ledge, built from flat primitives.
//       the eyes are the only emissive things in the whole scene: their
//       brightness is the cat's instrument envelope (Instrument.level()), so
//       bloom only ever happens where something is actually sounding.
//
//       motion is all springs (anticipation + overshoot + decay):
//         on a hit   -> head dips and rebounds, ears flick
//         laser      -> pupils + head follow the red dot; release = pounce
//         kneading   -> front paws alternate, body breathes with the pump
//         zoomies    -> a sprint and a skid back to the spot
//         dawn       -> head drops, eyes close, a small "z"
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------
@import "util.ck"
@import "sequencer.ck"

public class Cat extends GGen
{
    Track @ track;
    Night @ night;
    0 => int kind;              // index of the track (0 kick .. 7 old)
    1.0 => float s;             // size
    0.0 => float homeX;
    0.0 => float baseY;
    vec3 eyeCol; vec3 bodyCol; vec3 rimCol;

    // scene graph
    GGen torso; GGen head; GGen earL; GGen earR;
    FlatMaterial mBody; FlatMaterial mRim; FlatMaterial mEye; FlatMaterial mPupil;
    FlatMaterial mMark; FlatMaterial mTail; FlatMaterial mTailRim;
    GMesh eyeL; GMesh eyeR; GMesh pupL; GMesh pupR; GMesh pawL; GMesh pawR;
    GLines tail; GLines tailRim;
    GText zzz;
    FlatMaterial mMouth; FlatMaterial mNose; GMesh mouth;   // the singer's mouth (mew)

    // animation state
    0.0 => float vis;           // 0 = only a dark shape, 1 = rim-lit cat
    0.0 => float open;          // eyelids 0..1
    Spring bob; Spring ear; Spring jump; Spring dash; Spring tilt;
    0 => int seenHits;
    0 => int seenPounce;
    0 => int seenZoom;
    0.0 => float blinkT;
    0.0 => float peekT;         // sleeping cats peek: the "scent" of life 2
    0.0 => float t;
    0.0 => float kneadAmt;      // 0..1 while being held
    0.0 => float offstage;      // mew: slides in from the right
    0.0 => float lookX; 0.0 => float lookY;

    fun void setup( Track tr, Night n, int k, float size, vec3 eye, vec3 body, vec3 rim )
    {
        tr @=> track; n @=> night; k => kind; size => s;
        eye => eyeCol; body => bodyCol; rim => rimCol;
        mBody.color( body ); mRim.color( @(0,0,0) ); mPupil.color( Col.hex( 0x050308 ) );
        mTail.color( body ); mTailRim.color( @(0,0,0) );
        Math.random2f( 1, 5 ) => blinkT; Math.random2f( 2, 7 ) => peekT;
        Math.random2f( 0, 10 ) => t;

        torso --> this; head --> torso;
        // tail (drawn first, behind)
        tailRim --> torso; tailRim.width( 0.15 ); tailRim.posZ( -0.02 );
        tail --> torso; tail.width( 0.09 ); tail.posZ( -0.01 );

        // body: rim circle behind a body circle = moonlight edge
        if( kind == 6 )   // the 8-bit cat is made of squares
        {
            Mk.rect( torso, 0.98, 0.78, mRim ).pos( @(0, 0.40, 0.00) );
            Mk.rect( torso, 0.92, 0.72, mBody ).pos( @(0, 0.40, 0.01) );
        }
        else
        {
            Mk.circle( torso, 0.50, mRim ).pos( @(0, 0.42, 0.00) ).sca( @(1.08, 1.0, 1) );
            Mk.circle( torso, 0.47, mBody ).pos( @(0, 0.42, 0.01) ).sca( @(1.06, 0.96, 1) );
        }
        // markings
        if( kind == 2 ) { mMark.color( Col.hex( 0x3a3d50 ) ); Mk.circle( torso, 0.2, mMark ).pos( @(0, 0.34, 0.015) ).sca( @(0.9, 1.3, 1) ); }
        // front paws (knead)
        Mk.circle( torso, 0.11, mBody ) @=> pawL; pawL.pos( @(-0.2, 0.05, 0.02) );
        Mk.circle( torso, 0.11, mBody ) @=> pawR; pawR.pos( @(0.2, 0.05, 0.02) );

        // head
        head.pos( @(0, 0.98, 0.03) );
        earL --> head; earR --> head;
        [ @(-0.30, 0.10), @(-0.25, 0.50), @(-0.03, 0.27) ] @=> vec2 eL[];
        [ @(-0.35, 0.07), @(-0.27, 0.57), @(0.0, 0.27) ] @=> vec2 eLr[];
        [ @(0.30, 0.10), @(0.25, 0.50), @(0.03, 0.27) ] @=> vec2 eR[];
        [ @(0.35, 0.07), @(0.27, 0.57), @(0.0, 0.27) ] @=> vec2 eRr[];
        Mk.poly( earL, eLr, mRim ).posZ( -0.01 ); Mk.poly( earL, eL, mBody );
        Mk.poly( earR, eRr, mRim ).posZ( -0.01 ); Mk.poly( earR, eR, mBody );
        if( kind == 6 )
        {
            Mk.rect( head, 0.70, 0.56, mRim ).posZ( 0.0 );
            Mk.rect( head, 0.64, 0.50, mBody ).posZ( 0.01 );
        }
        else
        {
            Mk.circle( head, 0.37, mRim ).posZ( 0.0 );
            Mk.circle( head, 0.34, mBody ).posZ( 0.01 );
        }
        if( kind == 5 )   // siamese: dark mask
        {
            mMark.color( Col.hex( 0x0c0908 ) );
            Mk.circle( head, 0.22, mMark ).pos( @(0, -0.05, 0.015) ).sca( @(1.2, 0.9, 1) );
        }
        // the singer gets a nose and a mouth that moves with the formants
        if( kind == 5 )
        {
            mNose.color( Col.hex( 0x2a1c1c ) ); mMouth.color( Col.hex( 0x3a0c18 ) );
            [ @(-0.035, 0.0), @(0.035, 0.0), @(0.0, -0.035) ] @=> vec2 nz[];
            Mk.poly( head, nz, mNose ).pos( @(0, -0.075, 0.025) );
            Mk.circle( head, 0.06, mMouth ) @=> mouth; mouth.pos( @(0, -0.15, 0.025) ); mouth.sca( @(0.6, 0.05, 1) );
        }
        // eyes: almond whites that glow, slit pupils
        Mk.circle( head, 0.078, mEye ) @=> eyeL; eyeL.pos( @(-0.135, 0.02, 0.02) );
        Mk.circle( head, 0.078, mEye ) @=> eyeR; eyeR.pos( @(0.135, 0.02, 0.02) );
        if( kind == 6 ) { eyeL.sca( @(1, 1, 1) ); }
        Mk.circle( eyeL, 0.07, mPupil ) @=> pupL; pupL.posZ( 0.005 );
        Mk.circle( eyeR, 0.07, mPupil ) @=> pupR; pupR.posZ( 0.005 );

        zzz --> head; zzz.text( "z" ); zzz.size( 0.22 ); zzz.pos( @(0.42, 0.42, 0.05) ); zzz.color( @(0,0,0,0) );

        sca( s );
        250 => ear.k; 9 => ear.c;
        90 => jump.k; 7 => jump.c;
        40 => dash.k; 6 => dash.c;
        60 => tilt.k; 9 => tilt.c;
    }

    fun void place( float x, float y ) { x => homeX; y => baseY; }

    // world-space hit test (body + head)
    fun int contains( vec2 p )
    {
        posX() => float cx; posY() + 0.6 * s => float cy;
        p.x - cx => float dx; (p.y - cy) * 0.8 => float dy;
        return Math.sqrt( dx * dx + dy * dy ) < 0.62 * s;
    }

    // the dawn cats curl; the old cat starts that way
    fun int sleeping() { return track.asleep || (!track.awake && kind == 7); }

    fun void update( float dt )
    {
        t + dt => t;
        Math.min( dt, 1.0 / 20 ) => dt;

        // --- react to the sequencer --------------------------------------
        if( track.hits != seenHits )
        {
            track.hits => seenHits;
            if( night.state != Night.BREAK ) { bob.v - 1.4 => bob.v; ear.v + 9 => ear.v; }
        }
        if( night.pounce != seenPounce ) { night.pounce => seenPounce; if( track.awake ) jump.v + 7 => jump.v; }
        if( night.zoomies != seenZoom ) { night.zoomies => seenZoom; if( track.awake ) dash.v + Math.random2f( 9, 16 ) => dash.v; }

        // --- visibility + eyelids ------------------------------------------
        track.awake && !track.asleep => int up;
        0.0 => float vt; if( up || kind == 7 || track.asleep ) 1.0 => vt;
        Ease.toward( vis, vt, 1.6, dt ) => vis;   // the old cat is always faintly visible
        blinkT - dt => blinkT;
        float target;
        if( up )
        {
            1.0 => target;
            if( blinkT < 0 ) { 0.0 => target; if( blinkT < -0.12 ) Math.random2f( 2.5, 7 ) => blinkT; }
            if( night.laserOn ) 1.0 => target;   // nobody blinks during the laser
        }
        else
        {
            0.0 => target;
            peekT - dt => peekT;
            // a sleeping cat sometimes peeks: the hint that it can be woken
            if( !sleeping() && peekT < 0 ) { 0.35 => target; if( peekT < -0.5 ) Math.random2f( 3, 8 ) => peekT; }
        }
        8.0 => float orate; if( up ) 22.0 => orate;
        Ease.toward( open, target, orate, dt ) => open;

        // --- eye light = instrument envelope ---------------------------------
        track.inst.level() => float lvl;
        if( night.state == Night.BREAK && up ) 0.5 + 0.5 * Math.exp( -((now - track.lastHit) / second) * 6 ) => lvl;
        float glow;
        if( up ) 0.7 + 4.5 * lvl => glow;
        else 0.25 + 0.4 * (!sleeping()) => glow;
        eyeCol => vec3 ec;
        if( night.catnip > 0 ) Col.mix( eyeCol, @(eyeCol.y, eyeCol.z, eyeCol.x) * 1.3, 0.6 ) => ec;
        mEye.color( ec * glow * Math.max( open, 0.15 ) );
        eyeL.scaY( 0.12 + 0.68 * open ); eyeR.scaY( 0.12 + 0.68 * open );
        // pupils: slit when bright, round in the dark break, wide when hunting
        0.28 => float pw; if( night.laserOn ) 0.55 => pw; if( night.state == Night.BREAK ) 0.85 => pw;
        pupL.sca( @(pw, 0.95, 1) ); pupR.sca( @(pw, 0.95, 1) );

        // --- rim light / body reveal -----------------------------------------
        mRim.color( rimCol * vis ); tailRim.color( rimCol * vis );
        mBody.color( bodyCol * (0.12 + 0.88 * vis) ); tail.color( bodyCol * (0.12 + 0.88 * vis) );

        // --- looking: at the laser, otherwise idly around --------------------
        float lx; float ly;
        if( night.laserOn && up )
        {
            night.laserPos.x - posX() => float dx; night.laserPos.y - (posY() + s) => float dy;
            Math.sqrt( dx * dx + dy * dy ) + 0.001 => float d;
            dx / d => lx; dy / d => ly;
        }
        else { 0.4 * Math.sin( t * 0.37 + kind ) => lx; 0.2 * Math.sin( t * 0.23 ) => ly; }
        Ease.toward( lookX, lx, 12, dt ) => lookX; Ease.toward( lookY, ly, 12, dt ) => lookY;
        pupL.pos( @(lookX * 0.035, lookY * 0.02, 0.005) ); pupR.pos( @(lookX * 0.035, lookY * 0.02, 0.005) );
        // head tilts toward the dot
        0.0 => float tiltTarget; if( night.laserOn && up ) -lookX * 0.25 => tiltTarget;
        tilt.x + (tiltTarget - tilt.x) * Math.min( 1, dt * 8 ) => tilt.x;
        tilt.step( dt );

        // --- the mouth: jaw from F1, width from F2, both scaled by the envelope ---
        if( kind == 5 )
        {
            track.inst.jaw * Math.min( 1, lvl * 1.6 ) => float o;
            mouth.sca( @(0.45 + 0.7 * track.inst.lips * (0.4 + o), 0.06 + 1.1 * o, 1) );
            mouth.posY( -0.15 - 0.03 * o );
            mMouth.color( Col.hex( 0x3a0c18 ) * (0.4 + 0.6 * vis) + Col.hex( 0xff7a9a ) * 0.08 * o );
        }

        // --- springs -> transforms ---------------------------------------
        bob.step( dt ) => float b; ear.step( dt ) => float e; jump.step( dt ) => float j; dash.step( dt ) => float dsh;
        0.0 => float sleepDip; if( sleeping() ) -0.22 => sleepDip;
        head.posY( 0.98 + 0.06 * b + sleepDip );
        head.rotZ( tilt.x + 0.35 * sleeping() );
        earL.rotZ( 0.05 * e ); earR.rotZ( -0.05 * e );

        // kneading: paws alternate, the body squashes a little
        Math.sin( t * 9 ) * kneadAmt => float kn;
        pawL.posY( 0.05 + 0.07 * Math.max( 0, kn ) ); pawR.posY( 0.05 + 0.07 * Math.max( 0, -kn ) );
        torso.sca( @(1 + 0.03 * kneadAmt * Math.sin( t * 18 ), 1 - 0.02 * b - 0.03 * kneadAmt, 1) );

        // mew slides in from offstage
        0.0 => float off; if( kind == 5 && !track.awake ) 9.0 => off;
        Ease.toward( offstage, off, 2.2, dt ) => offstage;
        pos( @(homeX + dsh * 0.06 + offstage, baseY + Math.max( 0, j ) * 0.03, posZ()) );

        // --- tail: a slow sway that speeds up with the music ------------------
        vec2 pts[12];
        0.5 + 1.1 * up + 2.5 * lvl => float spd;
        for( 0 => int i; i < 12; i++ )
        {
            i / 11.0 => float u;
            0.42 + 0.35 * u + 0.1 * Math.sin( t * spd * 0.7 + u * 3 ) * u => float x;
            0.12 + 0.75 * u * u + 0.08 * Math.sin( t * spd + u * 4 ) * u => float y;
            if( sleeping() ) { 0.3 + 0.5 * Math.cos( u * 2.6 ) => x; 0.05 + 0.1 * Math.sin( u * 2.6 ) => y; }
            @(x, y) => pts[i];
        }
        tail.positions( pts ); tailRim.positions( pts );

        // --- z ---------------------------------------------------------------
        if( sleeping() )
        {
            (t * 0.5) % 1.0 => float zp;
            zzz.pos( @(0.4 + 0.15 * zp, 0.3 + 0.4 * zp, 0.05) );
            zzz.color( @(0.5, 0.52, 0.7, 0.8 * Math.sin( pi * zp ) * vis) );
        }
        else zzz.color( @(0, 0, 0, 0) );
    }
}
