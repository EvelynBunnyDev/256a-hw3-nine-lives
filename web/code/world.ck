//-----------------------------------------------------------------------------
// name: world.ck
// desc: World: everything that isn't a cat or a paw:
//       sky (a stack of thin bands, so it can be a gradient that changes
//       over the night), stars, the moon (its phase *is* the build-up meter;
//       scroll on it for tempo), a Hong Kong rooftop skyline in two parallax
//       layers (the Peak, IFC, Bank of China, Central Plaza, ICC, and the
//       harbourfront observation wheel, which turns with the tempo), the ledge, the catnip plant, the laser dot, and the few
//       words that appear on screen. we are *inside*: the cats sit on a
//       windowsill, framed by a curtain rod and two tied-back curtains,
//       looking out over the harbour.
//
//       palette: night indigo + sodium-lamp amber. the one accent (pink)
//       is spent only on the drop. pastel sky only at dawn.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck
//-----------------------------------------------------------------------------
@import "util.ck"
@import "sequencer.ck"

// the whole backdrop as one GGen. setup() builds the meshes once, layout()
// places them for the window's width, and update() (called by ChuGL every
// frame) only recolors, rescales and moves them. it never touches audio: it
// reads Night and Clock, and main.ck pushes in the few envelope values it needs.
public class World extends GGen
{
    Night @ night;
    Clock @ clock;
    // half the visible width in world units (5 * aspect), reset by layout()
    8.0 => float halfW;
    // the sill line. world is 10 units tall (y -5..5), so the cats sit a bit below centre
    -0.95 => float ledgeY;

    // sky
    40 => int NB;
    GMesh band[NB]; FlatMaterial mBand[NB];
    40 => int NS;
    GMesh star[NS]; FlatMaterial mStar[NS]; vec2 starP[NS]; float starPh[NS];
    // moon
    GGen moon; FlatMaterial mMoon; FlatMaterial mMask; GMesh moonDisc; GMesh mask;
    GText bpmText;
    // skyline
    GGen far; GGen near;
    FlatMaterial mFar; FlatMaterial mNear; FlatMaterial mWin[2];
    // window pool: all windows share one geometry and two materials (warm, cool)
    520 => int MAXW;
    GMesh wins[MAXW]; float winPh[MAXW]; 0 => int nWins;
    PlaneGeometry gWin; gWin.build( 1, 1, 1, 1 );
    // neon: hong kong signs hanging off the near blocks. bright in hue, low in
    // value, always under the bloom threshold, so they never outshine an eye.
    28 => int MAXN;
    GMesh neon[MAXN]; FlatMaterial mNeon[MAXN]; vec3 neonCol[MAXN]; float neonPh[MAXN]; 0 => int nNeon;
    [ 0xff3d8b, 0x37e0ff, 0xffb03a, 0x9b5cff, 0x4dff9a, 0xff5a3c ] @=> int NEON[];
    // the ICC's LED facade: a wave that rides the bar
    FlatMaterial mLed[6]; GMesh led[6];
    // Bank of China's diamond bracing
    GLines bocX;
    FlatMaterial mPeak;
    // the observation wheel
    GGen wheel; GLines wheelRim; GLines wheelHub; FlatMaterial mSpoke; FlatMaterial mCab;
    GMesh cabin[18]; 0.0 => float wheelAngle; vec2 wheelC; 1.45 => float wheelR;
    Instrument @ pulse;      // the cabins breathe with the kick (set by main.ck)
    // the room: curtains, rod, sill
    5 => int NF;
    GGen curtain[2]; GGen fold[2][NF]; FlatMaterial mCloth[2]; FlatMaterial mClothEdge; FlatMaterial mTie; FlatMaterial mRod;
    // gust: one spring shared by both curtains. seenDrop makes the drop kick it once, not every frame
    GMesh rod; Spring gust; 0 => int seenDrop;
    GText loc;
    // ledge
    FlatMaterial mLedge; FlatMaterial mLedgeRim; GMesh ledge; GMesh ledgeRim;
    // catnip
    GGen plant; FlatMaterial mPot; FlatMaterial mLeaf; GGen leaves[5];
    0.0 => float plantHover;  // 0..1, eased by main.ck while the mouse is over the pot
    // laser
    FlatMaterial mLaser; GMesh laser;
    // words
    GText counter; GText hint; GText toast; GText title; GText helpBox; GText chordText;
    FlatMaterial mPlate; GMesh plate;
    0 => int showHelp;
    "" => string extra;       // e.g. "bar 2/4", set by main.ck
    // christmas (the jingle bells set only): a tree across the harbour, garlands + baubles on the rod
    0 => int xmas;
    0.0 => float chordGlow;   // set by main.ck from the chord cat's envelope
    0.0 => float bellGlow;    // ...and from the siamese's
    GGen xg; FlatMaterial mTree; FlatMaterial mTrunk; FlatMaterial mTopStar; FlatMaterial mGarland;
    GMesh treeLights[36]; FlatMaterial mTL[36]; float tlPh[36];
    GMesh orn[18]; FlatMaterial mOrn[18]; vec3 ornCol[18];
    GLines swag[3]; GLines swagHi[3];
    GMesh bulb[30]; FlatMaterial mBulb[30]; vec3 bulbCol[30]; vec2 bulbAt[30];
    GGen bauble[5]; GLines ribbon[5]; FlatMaterial mBauble[5]; vec3 baubleCol[5]; Spring swing[5];
    [ 0xd8343c, 0xf2c14e, 0x4c7dd8, 0xe86aa8, 0x58c99a, 0xf5f0e6 ] @=> int XC[];
    // seconds left on screen for the toast and the hint; the last second is the fade
    0.0 => float toastT;
    0.0 => float hintT;

    // act-driven looks (0..1), smoothed
    0.0 => float dawnAmt; 0.0 => float breakAmt; 0.0 => float catAmt; 0.0 => float flash;
    0.0 => float t;
    0.0 => float parallax;

    // builds every mesh in the scene once. positions that depend on the window
    // width are left to layout(); colors that change over the night are left
    // to update(). n and c are the shared state this view reads from.
    fun void setup( Night n, Clock c )
    {
        n @=> night; c @=> clock;
        // flat materials can't do gradients, so the sky is 40 unit quads, each
        // with its own color, stretched into bands by layout()
        for( 0 => int i; i < NB; i++ ) { Mk.rect( this, 1, 1, mBand[i] ) @=> band[i]; }
        for( 0 => int i; i < NS; i++ )
        {
            Mk.circle( this, Math.random2f( 0.008, 0.022 ), mStar[i] ) @=> star[i];
            // x is a fraction of halfW (scaled in layout), y is absolute: stars only above the skyline
            @(Math.random2f( -1, 1 ), Math.random2f( 0.5, 5 )) => starP[i];
            Math.random2f( 0, 6.28 ) => starPh[i];
        }
        // moon
        moon --> this;
        mMoon.color( Col.hex( 0xf3e7c4 ) );
        Mk.circle( moon, 0.55, mMoon ) @=> moonDisc;
        // the phase is faked: a slightly bigger sky-colored disc sits just in
        // front of the moon and slides off sideways as the charge builds
        Mk.circle( moon, 0.57, mMask ) @=> mask; mask.posZ( 0.01 );
        bpmText --> this; bpmText.size( 0.17 );

        // skyline: two layers of rectangles (random blocks), then the Hong Kong landmarks
        far --> this; near --> this;
        mFar.color( Col.hex( 0x1a1e3c ) ); mNear.color( Col.hex( 0x10132a ) );
        mWin[0].color( Col.hex( 0x7a5424 ) ); mWin[1].color( Col.hex( 0x4a5a7e ) );
        // fixed seed: the same skyline every run, so it reads as a place, not noise
        Math.srandom( 9 );
        // -11..11 is wider than a 16:9 or 16:10 frame (halfW 8 to 9), so parallax never shows an edge
        -11.0 => float x;
        while( x < 11 )
        {
            Math.random2f( 0.5, 1.4 ) => float w; Math.random2f( 0.5, 2.4 ) => float h;
            Mk.rect( far, w, h, mFar ).pos( @(x + w / 2, ledgeY + h / 2, -0.6) );
            addWindows( far, x, w, h, -0.59, 0.42 );
            x + w + Math.random2f( 0.0, 0.25 ) => x;
        }
        // Hong Kong: Victoria Peak behind everything
        mPeak.color( Col.hex( 0x0a0b1c ) );
        // a ridge line, closed along y = 0 so it fills down to the sill
        [ @(-11.0, 0.0), @(-11.0, 1.0), @(-8.5, 1.4), @(-6.0, 1.25), @(-3.5, 1.8), @(-1.5, 2.1), @(0.5, 1.85),
          @(2.5, 2.3), @(4.5, 1.9), @(6.5, 1.5), @(8.5, 1.7), @(11.0, 1.1), @(11.0, 0.0) ] @=> vec2 pk[];
        // added to this, not far: the mountain is too distant to move with the parallax
        Mk.poly( this, pk, mPeak ).pos( @(0, ledgeY, -0.75) );
        // landmarks (far layer): ICC, IFC, Bank of China, Central Plaza
        // z layering: towers at -0.61, their detail at -0.605, so details always draw in front
        Mk.rect( far, 0.62, 4.0, mFar ).pos( @(-6.4, ledgeY + 2.0, -0.61) );          // ICC
        Mk.rect( far, 0.48, 0.25, mFar ).pos( @(-6.4, ledgeY + 4.1, -0.61) );
        // six thin LED strips 0.1 apart down the ICC's face; pos() returns a GGen, so cast back to GMesh
        for( 0 => int i; i < 6; i++ ) (Mk.rect( far, 0.04, 3.7, mLed[i] ).pos( @(-6.65 + 0.1 * i, ledgeY + 2.05, -0.605) )) $ GMesh @=> led[i];
        Mk.rect( far, 0.7, 3.5, mFar ).pos( @(1.7, ledgeY + 1.75, -0.61) );            // IFC: setbacks + crown
        Mk.rect( far, 0.56, 0.45, mFar ).pos( @(1.7, ledgeY + 3.72, -0.61) );
        Mk.rect( far, 0.44, 0.35, mFar ).pos( @(1.7, ledgeY + 4.1, -0.61) );
        for( 0 => int i; i < 4; i++ ) Mk.rect( far, 0.05, 0.3, mFar ).pos( @(1.53 + 0.11 * i, ledgeY + 4.4, -0.61) );
        // the BoC's slanted top: a pentagon whose roof is cut on a diagonal
        [ @(-0.38, 0.0), @(0.38, 0.0), @(0.38, 2.4), @(-0.02, 3.15), @(-0.38, 2.7) ] @=> vec2 boc[];
        Mk.poly( far, boc, mFar ).pos( @(3.4, ledgeY, -0.61) );                         // Bank of China
        // one zigzag polyline traces the X bracing up the face and back down
        [ @(-0.36, 0.1), @(0.36, 0.9), @(-0.36, 1.7), @(0.36, 2.4), @(-0.02, 3.1),
          @(-0.36, 2.6), @(0.36, 1.7), @(-0.36, 0.9), @(0.36, 0.1) ] @=> vec2 bx[];
        bocX --> far; bocX.positions( bx ); bocX.width( 0.025 ); bocX.pos( @(3.4, ledgeY, -0.605) );
        // the two masts
        Mk.rect( far, 0.03, 0.55, mFar ).pos( @(3.32, ledgeY + 3.3, -0.61) );
        Mk.rect( far, 0.03, 0.45, mFar ).pos( @(3.45, ledgeY + 3.2, -0.61) );
        Mk.rect( far, 0.5, 2.6, mFar ).pos( @(5.3, ledgeY + 1.3, -0.61) );             // Central Plaza
        [ @(-0.25, 0.0), @(0.25, 0.0), @(0.0, 0.5) ] @=> vec2 cp[];
        Mk.poly( far, cp, mFar ).pos( @(5.3, ledgeY + 2.6, -0.61) );
        Mk.rect( far, 0.03, 0.6, mFar ).pos( @(5.3, ledgeY + 3.3, -0.61) );

        // the observation wheel on the harbourfront, behind the far blocks
        @(-3.7, ledgeY + 1.75) => wheelC;
        wheel --> far; wheel.pos( @(wheelC.x, wheelC.y, -0.65) );
        mSpoke.color( Col.hex( 0x1b1f3d ) ); mCab.color( Col.hex( 0x3a2a12 ) );
        // rim as a 64-segment closed polyline: 65 points, the last repeats the first
        vec2 rp[65];
        for( 0 => int i; i <= 64; i++ ) @(wheelR * Math.cos( 2 * pi * i / 64 ), wheelR * Math.sin( 2 * pi * i / 64 )) => rp[i];
        wheelRim --> wheel; wheelRim.positions( rp ); wheelRim.width( 0.035 ); wheelRim.color( Col.hex( 0x1b1f3d ) );
        vec2 hp[25];
        for( 0 => int i; i <= 24; i++ ) @(0.25 * Math.cos( 2 * pi * i / 24 ), 0.25 * Math.sin( 2 * pi * i / 24 )) => hp[i];
        wheelHub --> wheel; wheelHub.positions( hp ); wheelHub.width( 0.03 ); wheelHub.color( Col.hex( 0x1b1f3d ) );
        // 9 full-diameter bars rotated by pi/9 give 18 spokes, one per cabin
        for( 0 => int i; i < 9; i++ ) Mk.rect( wheel, 0.018, wheelR * 2, mSpoke ).rotZ( pi * i / 9 );
        for( 0 => int i; i < 18; i++ ) { Mk.circle( wheel, 0.065, mCab ) @=> cabin[i]; }
        // A-frame legs (not rotating). drawn in the wheel's frame, so the feet
        // sit at -wheelC.y + ledgeY: just under the sill line in world space
        [ @(-0.08, 0.0), @(0.08, 0.0), @(0.75, -wheelC.y + ledgeY - 0.1 + 0.0 ), @(0.6, -wheelC.y + ledgeY - 0.1) ] @=> vec2 legR[];
        Mk.poly( far, legR, mSpoke ).pos( @(wheelC.x, wheelC.y, -0.66) );
        [ @(-0.08, 0.0), @(0.08, 0.0), @(-0.6, -wheelC.y + ledgeY - 0.1), @(-0.75, -wheelC.y + ledgeY - 0.1) ] @=> vec2 legL[];
        Mk.poly( far, legL, mSpoke ).pos( @(wheelC.x, wheelC.y, -0.66) );
        // near layer: wider, lower blocks with bigger gaps, closer to the window
        -11.0 => x;
        while( x < 11 )
        {
            Math.random2f( 0.7, 1.8 ) => float w; Math.random2f( 0.2, 1.2 ) => float h;
            Mk.rect( near, w, h, mNear ).pos( @(x + w / 2, ledgeY + h / 2, -0.4) );
            addWindows( near, x, w, h, -0.39, 0.3 );
            // a sign or two hanging off the facade
            if( nNeon < MAXN && Math.random2f( 0, 1 ) < 0.7 )
            {
                Math.random2f( 0.3, 0.75 ) => float sh;
                // most hong kong signs hang vertically off the corner
                Math.random2f( 0, 1 ) < 0.7 => int vertical;
                NEON[Math.random2( 0, NEON.size() - 1 )] => int hc;
                Col.hex( hc ) => neonCol[nNeon];
                Math.random2f( 0, 50 ) => neonPh[nNeon];
                // vertical: somewhere along the roof, top allowed to poke above it. horizontal: centred on the facade
                if( vertical ) (Mk.rect( near, 0.11, sh, mNeon[nNeon] ).pos( @(x + Math.random2f( 0.05, w - 0.05 ), ledgeY + Math.random2f( 0.15, Math.max( 0.2, h + 0.15 - sh / 2 ) ), -0.385) )) $ GMesh @=> neon[nNeon];
                else (Mk.rect( near, sh * 0.8, 0.09, mNeon[nNeon] ).pos( @(x + w / 2, ledgeY + Math.random2f( 0.1, h * 0.8 + 0.1 ), -0.385) )) $ GMesh @=> neon[nNeon];
                nNeon++;
            }
            x + w + Math.random2f( 0.1, 0.6 ) => x;
        }
        // curtains: each fold hangs from the rod, gathers at a tie-back, flares to the sill
        mCloth[0].color( Col.hex( 0x2b1422 ) ); mCloth[1].color( Col.hex( 0x3c1d2f ) );
        mClothEdge.color( Col.hex( 0x5a3550 ) ); mTie.color( Col.hex( 0x6b4a2a ) ); mRod.color( Col.hex( 0x1c1418 ) );
        // the tie-back sits at y = 0.65, about level with the cats' heads
        5.35 => float topY; topY - 0.75 - 3.95 => float tieY;
        for( 0 => int c; c < 2; c++ )
        {
            curtain[c] --> this;
            for( 0 => int i; i < NF; i++ )
            {
                fold[c][i] --> curtain[c];
                i / (NF $ float) => float f0; (i + 1) / (NF $ float) => float f1;
                tieY - topY => float yt; (ledgeY - topY) => float ys;
                // fold i is the slice f0..f1 of the cloth: 1.45 wide at the rod,
                // pinched to 0.42 at the tie, flared to 0.85 at the sill. the
                // origin is at the rod, so rotZ on a fold swings it from the top
                [ @(1.45 * f0, 0.0), @(1.45 * f1, 0.0), @(0.42 * f1, yt), @(0.85 * f1, ys), @(0.85 * f0, ys), @(0.42 * f0, yt) ] @=> vec2 pts[];
                // alternate two shades so the folds read without any lighting
                Mk.poly( fold[c][i], pts, mCloth[i % 2] );
            }
            // the outermost fold catches the moonlight on its edge
            [ @(1.42, 0.0), @(1.47, 0.0), @(0.44, tieY - topY), @(0.4, tieY - topY) ] @=> vec2 e1[];
            [ @(0.4, tieY - topY), @(0.44, tieY - topY), @(0.87, ledgeY - topY), @(0.82, ledgeY - topY) ] @=> vec2 e2[];
            // a hair in front of the cloth so the two don't z-fight
            Mk.poly( fold[c][NF - 1], e1, mClothEdge ).posZ( 0.001 );
            Mk.poly( fold[c][NF - 1], e2, mClothEdge ).posZ( 0.001 );
            Mk.rect( curtain[c], 0.62, 0.09, mTie ).pos( @(0.27, tieY - topY, 0.01) ).rotZ( -0.12 );
        }
        Mk.rect( this, 1, 1, mRod ) @=> rod;
        // stiff but barely damped: the drop's gust sways the curtains for a few seconds
        180 => gust.k; 3 => gust.c;
        loc --> this; loc.size( 0.13 ); loc.controlPoints( @(0, 0.5) );
        // the sill: dark wood with a lit lip
        mLedge.color( Col.hex( 0x140e0c ) ); mLedgeRim.color( Col.hex( 0x3a2a24 ) );
        Mk.rect( this, 1, 1, mLedge ) @=> ledge;
        Mk.rect( this, 1, 1, mLedgeRim ) @=> ledgeRim;

        // catnip plant: a pot and five leaves
        plant --> this;
        mPot.color( Col.hex( 0x2a1c16 ) ); mLeaf.color( Col.hex( 0x1d3a24 ) );
        [ @(-0.16, 0.0), @(0.16, 0.0), @(0.2, 0.26), @(-0.2, 0.26) ] @=> vec2 pot[];
        Mk.poly( plant, pot, mPot ).posZ( 0.02 );
        for( 0 => int i; i < 5; i++ )
        {
            // each leaf gets its own GGen pivot at the rim of the pot, so it sways from the base
            leaves[i] --> plant; leaves[i].pos( @(0, 0.24, 0.01) );
            [ @(-0.05, 0.0), @(0.05, 0.0), @(0.0, 0.42) ] @=> vec2 lf[];
            Mk.poly( leaves[i], lf, mLeaf );
            // fanned out 0.38 rad apart around vertical
            leaves[i].rotZ( (i - 2) * 0.38 );
        }

        // black until update() turns it on; z = 1 puts it in front of the cats
        mLaser.color( @(0, 0, 0) );
        Mk.circle( this, 0.055, mLaser ) @=> laser; laser.posZ( 1.0 );

        // words
        [ counter, hint, toast, title, helpBox, chordText ] @=> GText words[];
        for( 0 => int i; i < words.size(); i++ ) words[i] --> this;
        counter.size( 0.2 ); hint.size( 0.16 ); toast.size( 0.26 ); title.size( 0.17 ); chordText.size( 0.13 );
        // the help card floats above everything (z 2), text just in front of its plate
        helpBox.size( 0.165 ); helpBox.posZ( 2.01 );
        title.text( "nine lives" );
        // controlPoints set the text anchor: (0, 0.5) = left edge, (1, 0.5) = right edge
        title.controlPoints( @(0, 0.5) ); hint.controlPoints( @(0, 0.5) ); chordText.controlPoints( @(0, 0.5) );
        counter.controlPoints( @(1, 0.5) ); counter.text( "1/9" );
        helpBox.maxWidth( 9.0 ); helpBox.align( 0 );
        mPlate.color( Col.hex( 0x05060c ) );
        Mk.rect( this, 1, 1, mPlate ) @=> plate; plate.posZ( 2.0 );
        helpBox.text( helpText() );
        // help starts hidden: transparent text, and update() keeps the plate at scale 0
        helpBox.color( @(0, 0, 0, 0) );
    }

    // scatters lit windows over one block (x is its left edge, w by h its size)
    // on a 0.15 x 0.17 grid, each cell kept with probability density. z puts
    // them just in front of their block. capped at MAXW for the whole city.
    fun void addWindows( GGen layer, float x, float w, float h, float z, float density )
    {
        for( 0.16 => float wy; wy < h - 0.12; 0.17 +=> wy )
            for( 0.1 => float wx; wx < w - 0.08; 0.15 +=> wx )
                if( nWins < MAXW && Math.random2f( 0, 1 ) < density )
                {
                    0 => int wc; if( Math.random2f( 0, 1 ) < 0.3 ) 1 => wc;   // mostly warm, some cool office light
                    // shared unit quad + shared material: hundreds of windows, two materials
                    new GMesh( gWin, mWin[wc] ) @=> wins[nWins]; wins[nWins] --> layer;
                    wins[nWins].sca( @(0.06, 0.08, 1) );
                    wins[nWins].pos( @(x + wx, ledgeY + wy, z) );
                    Math.random2f( 0, 100 ) => winPh[nWins];
                    nWins++;
                }
    }

    // the christmas layer. built once, only for the jingle bells set.
    // a tree on the harbourfront plus garlands and baubles on the curtain rod.
    // the xmas flag makes it safe to call twice and switches on its update block.
    fun void buildXmas()
    {
        if( xmas ) return;
        1 => xmas;
        xg --> this;
        mTree.color( Col.hex( 0x0d2a1b ) ); mTrunk.color( Col.hex( 0x1a1210 ) ); mGarland.color( Col.hex( 0x17402a ) );
        // the tree stands on the harbourfront, between the far blocks and the near roofs
        GGen tree --> xg; tree.pos( @(-1.15, ledgeY, -0.5) );
        Mk.rect( tree, 0.14, 0.35, mTrunk ).pos( @(0, 0.17, 0) );
        // each tier: [ half-width, base height, triangle height ], narrowing upward
        [ [1.05, 0.30, 1.25], [0.85, 0.95, 1.0], [0.65, 1.5, 0.8], [0.45, 2.0, 0.6] ] @=> float tiers[][];
        for( 0 => int i; i < 4; i++ )
        {
            [ @(-tiers[i][0], 0.0), @(tiers[i][0], 0.0), @(0.0, tiers[i][2]) ] @=> vec2 tri[];
            // each tier slightly in front of the one below it
            Mk.poly( tree, tri, mTree ).pos( @(0, tiers[i][1], 0.001 * i) );
        }
        // the star: a 5-point polygon, it glows when the bells ring
        // 10 vertices alternating outer (0.17) and inner (0.07) radius, first point straight up
        vec2 sp[10];
        for( 0 => int i; i < 10; i++ ) { (i % 2 ? 0.07 : 0.17) => float r; pi / 2 + i * pi / 5 => float a; @(r * Math.cos( a ), r * Math.sin( a )) => sp[i]; }
        mTopStar.color( Col.hex( 0xf2c14e ) );
        Mk.poly( tree, sp, mTopStar ).pos( @(0, 2.62, 0.01) );
        // fairy lights + baubles on the tree
        // own seed so the decorations land the same way every time
        Math.srandom( 25 );
        for( 0 => int i; i < 36; i++ )
        {
            // w narrows linearly toward the 2.6 tip, so lights stay inside the cone
            Math.random2f( 0.35, 2.45 ) => float y; (2.6 - y) / 2.6 * 1.0 => float w;
            Mk.circle( tree, 0.018, mTL[i] ) @=> treeLights[i];
            treeLights[i].pos( @(Math.random2f( -w, w ) * 0.85, y, 0.01) );
            Math.random2f( 0, 6.28 ) => tlPh[i];
        }
        for( 0 => int i; i < 18; i++ )
        {
            Math.random2f( 0.4, 2.3 ) => float y; (2.6 - y) / 2.6 * 0.95 => float w;
            Mk.circle( tree, 0.04, mOrn[i] ) @=> orn[i];
            orn[i].pos( @(Math.random2f( -w, w ) * 0.8, y, 0.012) );
            Col.hex( XC[i % XC.size()] ) => ornCol[i];
        }
        // garlands: three swags hanging from the curtain rod, with bulbs
        0 => int nb;
        for( 0 => int g; g < 3; g++ )
        {
            // a thick dark line with a thin lighter one on top reads as a rounded garland
            swag[g] --> xg; swagHi[g] --> xg;
            swag[g].width( 0.11 ); swagHi[g].width( 0.04 );
            swag[g].posZ( 0.165 ); swagHi[g].posZ( 0.166 );
        }
        // XC[i % 5] skips the last color (cream), so bulbs are always colored
        for( 0 => int i; i < 30; i++ ) { Mk.circle( xg, 0.035, mBulb[i] ) @=> bulb[i]; Col.hex( XC[i % 5] ) => bulbCol[i]; }
        // baubles on ribbons, swinging a little
        for( 0 => int i; i < 5; i++ )
        {
            // the bauble GGen's origin is the hook on the rod, so rotZ swings it like a pendulum
            bauble[i] --> xg; ribbon[i] --> bauble[i]; ribbon[i].width( 0.012 ); ribbon[i].color( Col.hex( 0x5a4a3a ) );
            // every other one hangs 0.15 lower
            Mk.circle( bauble[i], 0.11, mBauble[i] ).pos( @(0, -0.55 - 0.15 * (i % 2), 0.002) );
            [ @(0.0, 0.0), @(0.0, -0.45 - 0.15 * (i % 2)) ] @=> vec2 sl[];
            ribbon[i].positions( sl );
            Col.hex( XC[(i * 2) % XC.size()] ) => baubleCol[i];
            // soft, lightly damped springs with a random first push so they don't swing in step
            40 => swing[i].k; 1.2 => swing[i].c;
            Math.random2f( -0.5, 0.5 ) => swing[i].v;
        }
        layoutXmas();
    }
    // fits the garlands and baubles to the current rod width. called from
    // layout() on every resize; does nothing until buildXmas() has run.
    fun void layoutXmas()
    {
        if( !xmas ) return;
        5.0 => float rodY; 0 => int nb;
        for( 0 => int g; g < 3; g++ )
        {
            // the rod minus 1.2 at each end (where the curtains gather), cut into three equal spans
            -halfW + 1.2 + g * (2 * halfW - 2.4) / 3 => float x0; x0 + (2 * halfW - 2.4) / 3 => float x1;
            vec2 pts[24];
            // half a sine period: pinned at both ends, sagging 0.55 in the middle
            for( 0 => int i; i < 24; i++ ) { i / 23.0 => float u; @(x0 + (x1 - x0) * u, rodY - 0.55 * Math.sin( pi * u )) => pts[i]; }
            swag[g].positions( pts ); swagHi[g].positions( pts );
            // ten bulbs per swag at cell centres, hung 0.04 under the garland line
            for( 0 => int k; k < 10; k++ ) { (k + 0.5) / 10.0 => float u; @(x0 + (x1 - x0) * u, rodY - 0.55 * Math.sin( pi * u ) - 0.04) => bulbAt[nb]; bulb[nb].pos( @(bulbAt[nb].x, bulbAt[nb].y, 0.167) ); nb++; }
        }
        for( 0 => int i; i < 5; i++ ) bauble[i].pos( @(-halfW + 2.2 + i * (2 * halfW - 4.4) / 4, rodY + 0.02, 0.164) );
    }

    // the help card text. built as one string so GText can lay it out in a
    // single block; the columns are lined up with spaces.
    fun string helpText()
    {
        return
        "nine lives  —  how to play\n\n" +
        "click a paw            place / remove a step\n" +
        "drag across paws       paint steps\n" +
        "scroll on a paw        higher paw = louder / higher note\n" +
        "right-click a paw      clear it\n" +
        "click closed eyes      wake that cat\n" +
        "click an awake cat     hear it\n" +
        "hold on a cat          making biscuits (deeper pump)\n" +
        "hold L                 laser pointer: x = filter, let go = pounce\n" +
        "double-click the sky   zoomies (double-time drums)\n" +
        "type  m e o w          ...\n" +
        "the plant on the ledge catnip\n" +
        "scroll on an awake cat change its voice\n" +
        "[  ]                   phrase length, 1-4 bars\n" +
        "scroll on the moon     tempo   (or up / down)\n\n" +
        "space play/pause   s save   o load   r record   p screenshot\n" +
        "f fullscreen   d dawn   n new night   tab wake everyone   h close";
    }

    // anchor points shared by layout(), the hit tests and main.ck.
    // the moon hangs 2.45 in from the right edge so it follows the window width
    fun vec2 moonPos() { return @(halfW - 2.45, 3.45); }
    fun vec2 plantPos() { return @(-halfW + 0.55, ledgeY); }
    // the wall clock under the title: the acts of the night mapped to a time.
    // charge 0..1 reads 1 am to 2 am; dawn counts up two minutes a bar from 5:30
    // and stops at 5:59; morning is always 6:12.
    fun string clockface()
    {
        if( night.state >= Night.MORNING ) return "hong kong  ·  6:12 am";
        if( night.state == Night.DAWN ) return "hong kong  ·  5:" + Std.itoa( 30 + Math.min( 29, night.dawnBar * 2 ) $ int ) + " am";
        if( night.state >= Night.BREAK ) return "hong kong  ·  3:00 am";
        return "hong kong  ·  " + Std.itoa( 1 + (night.charge * 1.99) $ int ) + " am";
    }
    // hit tests in world coords. the moon's target (0.7) is a little bigger than
    // the 0.55 disc so scrolling for tempo is forgiving; the plant's box covers pot and leaves.
    fun int onMoon( vec2 p ) { moonPos() => vec2 m; return Math.hypot( p.x - m.x, p.y - m.y ) < 0.7; }
    fun int onPlant( vec2 p ) { plantPos() => vec2 m; return Math.fabs( p.x - m.x ) < 0.3 && p.y > m.y - 0.05 && p.y < m.y + 0.8; }

    // on-screen messages. the timer is the lifetime in seconds; update() uses
    // it as alpha (clamped to 0..1), so each message fades out over its last second.
    fun void say( string s ) { toast.text( s ); 3.0 => toastT; }
    fun void setHint( string s ) { hint.text( s ); 6.0 => hintT; }

    // places everything that depends on the window width. hw is half the
    // visible width in world units (5 * aspect, from main.ck). called at start
    // and whenever the aspect ratio changes, so nothing is ever laid out per frame.
    fun void layout( float hw )
    {
        hw => halfW;
        // sky bands from the ledge to the top of the frame
        // y0 starts 0.3 under the sill so no black gap shows at the horizon
        ledgeY - 0.3 => float y0; 5.3 => float y1;
        (y1 - y0) / NB => float bh;
        // +0.01 overlap hides seams between bands; +2 width overshoots both edges
        for( 0 => int i; i < NB; i++ ) band[i].pos( @(0, y0 + bh * (i + 0.5), -1.0) ).sca( @(hw * 2 + 2, bh + 0.01, 1) );
        for( 0 => int i; i < NS; i++ ) star[i].pos( @(starP[i].x * hw, starP[i].y, -0.95) );
        moon.pos( @(moonPos().x, moonPos().y, -0.8) );
        bpmText.pos( @(moonPos().x, moonPos().y - 0.85, 0.5) );
        // the sill sits in front of the skyline (z 0.12) but behind the cats (z 0.2+)
        ledge.pos( @(0, ledgeY - 0.2, 0.12) ).sca( @(hw * 2 + 2, 0.4, 1) );
        ledgeRim.pos( @(0, ledgeY - 0.03, 0.125) ).sca( @(hw * 2 + 2, 0.06, 1) );
        plant.pos( @(plantPos().x, ledgeY, 0.18) );
        // one curtain shape, mirrored with a negative x scale for the right side
        curtain[0].pos( @(-hw, 5.35, 0.15) );
        curtain[1].pos( @(hw, 5.35, 0.15) ).sca( @(-1, 1, 1) );
        rod.pos( @(0, 5.05, 0.16) ).sca( @(hw * 2 + 1, 0.07, 1) );
        loc.pos( @(-hw + 0.35, 4.47, 0.5) );
        layoutXmas();
        counter.pos( @(hw - 0.35, -4.8, 0.5) );
        hint.pos( @(-hw + 0.35, -4.8, 0.5) );
        title.pos( @(-hw + 0.35, 4.72, 0.5) );
        chordText.pos( @(-hw + 0.35, 4.45, 0.5) );
        toast.pos( @(0, 0.0 + 2.3, 0.5) );
        helpBox.pos( @(0, 0.3, 2.01) );
    }

    // sky gradient for the current act. u = 0 at the horizon, 1 at the top
    // layers the looks in order (night, catnip, dawn, drop flash) by the eased
    // amounts, then darkens the lot for the break. returns linear rgb.
    fun vec3 skyAt( float u )
    {
        // pow 0.6 pushes the dark top down, so most of the sky is deep and only the horizon glows
        Col.mix( Col.hex( 0x1f2250 ), Col.hex( 0x06071a ), Math.pow( u, 0.6 ) ) => vec3 c;
        // catnip: the night turns saturated violet
        Col.mix( Col.hex( 0x5a1460 ), Col.hex( 0x12052a ), u ) => vec3 cn;
        Col.mix( c, cn, catAmt ) => c;
        // dawn: peach horizon, pink middle, pale blue top
        // two segments, joined at u = 0.35
        vec3 d;
        if( u < 0.35 ) Col.mix( Col.hex( 0xffd2a1 ), Col.hex( 0xf3b6c4 ), u / 0.35 ) => d;
        else Col.mix( Col.hex( 0xf3b6c4 ), Col.hex( 0x92a9d9 ), (u - 0.35) / 0.65 ) => d;
        Col.mix( c, d, dawnAmt ) => c;
        // the drop: one pink flash from the horizon up
        // added, not mixed, and fading to nothing by u ~ 0.77
        c + Col.hex( 0xff3d8b ) * flash * Math.max( 0, 1 - u * 1.3 ) => c;
        return c * (1 - breakAmt);
    }

    // per-frame animation, called by ChuGL's scene graph with the frame's dt
    // in seconds. everything here is graphics time: it eases toward targets
    // read from Night, Clock and the instrument envelopes, and schedules nothing.
    fun void update( float dt )
    {
        // clamp a long frame (window drag, load hitch) so eases don't jump
        Math.min( dt, 1.0 / 20 ) => dt;
        t + dt => t;
        night.state => int st;
        // eased act amounts. rates are 1/seconds: dawn arrives over ~5 s, the
        // break cuts in fast, catnip in about a third of a second.
        // breakAmt stops at 0.93 so the break is dark, never pure black
        Ease.toward( dawnAmt, (st >= Night.DAWN) * 1.0, 0.18, dt ) => dawnAmt;
        Ease.toward( breakAmt, (st == Night.BREAK) * 0.93, 6, dt ) => breakAmt;
        Ease.toward( catAmt, (night.catnip > 0) * 1.0, 3, dt ) => catAmt;
        // lives.ck sets flash to 1 on the drop; it decays here
        Ease.toward( flash, 0, 1.6, dt ) => flash;

        // sample the gradient at each band's centre
        for( 0 => int i; i < NB; i++ ) mBand[i].color( skyAt( (i + 0.5) / NB ) );
        for( 0 => int i; i < NS; i++ )
        {
            // twinkle by brightness, between 0.05 and 0.45 of a cool white
            mStar[i].color( @(0.5, 0.5, 0.65) * (0.25 + 0.2 * Math.sin( t * 1.3 + starPh[i] )) * (1 - breakAmt) );
            // stars shrink away, gone by halfway into dawn
            star[i].sca( Math.max( 0, 1 - 2 * dawnAmt ) );
        }

        // moon: phase = charge. the mask (sky-colored) slides off as the night builds
        // the mask takes the exact sky color at the moon's height (same y0, y1 as
        // layout's bands), so it disappears against the sky and only the moon reads
        skyAt( (moonPos().y - (ledgeY - 0.3)) / (5.3 - (ledgeY - 0.3)) ) => vec3 behind;
        mMask.color( behind );
        night.charge => float ch;
        // break and drop: the moon is full whatever the charge says
        if( st >= Night.BREAK && st <= Night.DROP ) 1.0 => ch;
        // at 0.12 it covers all but a thin crescent; past 1.12 (0.55 + 0.57) it clears the disc
        mask.posX( 0.12 + ch * 1.15 );
        mask.sca( (ch < 0.99) * (1 - dawnAmt) );   // full (or dawn): no mask to give itself away
        // moon brightness multiplier. 0.75 keeps it under the bloom threshold
        0.75 => float mb;
        // 1.1..1.7 pushes the linear color past 1.0, so the full moon starts to bloom, pulsing about once a second
        if( ch >= 1 ) 1.1 + 0.6 * (0.5 + 0.5 * Math.sin( t * 6 )) => mb;      // full: it glows (it's about to happen)
        if( st == Night.DROP ) 1.6 => mb;
        // at dawn the moon fades into the sky color instead of dimming to black
        mMoon.color( Col.mix( Col.hex( 0xf3e7c4 ) * mb, skyAt( 0.75 ), dawnAmt ) * (1 - breakAmt * 0.5) );
        // and sets a little
        moon.posY( moonPos().y - dawnAmt * 1.2 );
        bpmText.text( Std.itoa( clock.bpm $ int ) + " bpm" + extra );
        Col.mix( @(0.35, 0.36, 0.5), @(0.12, 0.1, 0.18), dawnAmt ) => vec3 bc;
        bpmText.color( @(bc.x, bc.y, bc.z, 0.9 * (1 - breakAmt)) );

        // parallax follows the mouse a little (a reason for it to move)
        // mouse x as -0.5..0.5 of the window (max 1 guards a zero-size window).
        // layers slide against the mouse, the near one twice as far, like moving your head
        GWindow.mousePos().x / Math.max( 1, GWindow.windowSize().x ) - 0.5 => float mx;
        Ease.toward( parallax, mx, 2, dt ) => parallax;
        far.posX( -parallax * 0.25 ); near.posX( -parallax * 0.5 );
        mFar.color( Col.mix( Col.hex( 0x1a1e3c ), Col.hex( 0x6d6a8e ), dawnAmt ) * (1 - breakAmt) );
        mNear.color( Col.mix( Col.hex( 0x10132a ), Col.hex( 0x3c3a55 ), dawnAmt ) * (1 - breakAmt) );
        // the city's own lights: off at dawn and in the break
        (1 - dawnAmt) * (1 - breakAmt) => float cityOn;
        // neon: steady, with the odd tired tube that stutters
        for( 0 => int i; i < nNeon; i++ )
        {
            // 0.22 (0.4 on catnip) times a color of at most 1.0 stays under the bloom threshold
            0.22 => float b;
            // every fifth sign is tired: for the short stretch where its slow sine
            // tops 0.93 it flickers on or off at random each frame
            if( (i % 5) == 0 && Math.sin( t * 0.7 + neonPh[i] ) > 0.93 ) 0.22 * (Math.random2f( 0, 1 ) > 0.5) => b;
            if( night.catnip > 0 ) 0.4 => b;
            mNeon[i].color( neonCol[i] * b * cityOn );
        }
        // ICC facade: a slow wave across the strips, one cycle per bar
        // clock.phase() is the smooth 0..1 position in the bar; each strip lags
        // the last by 1/6 of a cycle, so the crest travels across the face
        clock.phase() => float ph;
        for( 0 => int i; i < 6; i++ )
            mLed[i].color( Col.hex( 0x37e0ff ) * (0.05 + 0.13 * (0.5 + 0.5 * Math.sin( 2 * pi * (ph - i / 6.0) ))) * cityOn );
        bocX.color( Col.hex( 0xc8d4ff ) * 0.12 * cityOn );
        for( 0 => int i; i < nWins; i++ )
        {
            // windows go on and off slowly, like a city at 2am
            // one sine cycle is ~2 minutes (2 pi / 0.05); above -0.2 means lit a bit over half the time.
            // windows share two materials, so they're switched by scale, not color
            (Math.sin( t * 0.05 + winPh[i] ) > -0.2) => int lit;
            lit * (1 - dawnAmt) * (1 - breakAmt) => float ws;
            wins[i].sca( @(0.06 * ws, 0.08 * ws, 1) );
        }
        mPeak.color( Col.mix( Col.hex( 0x0a0b1c ), Col.hex( 0x9a8fb0 ), dawnAmt ) * (1 - breakAmt) );
        // the wheel turns with the tempo (stops when paused); cabins breathe with the kick
        // 0.09 rad/s at 150 bpm, scaled by tempo. only the cabins move: rim and
        // hub look the same at any angle, and the dim spokes stay put
        if( clock.playing ) wheelAngle + dt * 0.09 * (clock.bpm / 150.0) => wheelAngle;
        for( 0 => int i; i < 18; i++ )
        {
            wheelAngle + 2 * pi * i / 18 => float a;
            cabin[i].pos( @(wheelR * Math.cos( a ), wheelR * Math.sin( a ), 0.01) );
        }
        // kick envelope: pulse is set by main.ck after setup, hence the null check
        0.0 => float kl; if( pulse != null ) pulse.level() => kl;
        Col.mix( Col.hex( 0x1b1f3d ), Col.hex( 0x7a7290 ), dawnAmt ) * (1 - breakAmt) => vec3 sc;
        mSpoke.color( sc ); wheelRim.color( sc ); wheelHub.color( sc );
        // cabin glow 0.6..1.5 of a dim amber, so even a hard kick stays far under bloom
        mCab.color( Col.hex( 0x5a3d16 ) * (0.6 + 0.9 * kl) * (1 - dawnAmt * 0.7) * (1 - breakAmt) );
        mLedge.color( Col.mix( Col.hex( 0x140e0c ), Col.hex( 0x4a3a34 ), dawnAmt ) * (1 - 0.7 * breakAmt) );
        mLedgeRim.color( Col.mix( Col.hex( 0x3a2a24 ), Col.hex( 0xd8b090 ), dawnAmt ) * (1 - breakAmt) );
        // curtains: a slow breeze; the drop is a gust
        // edge detect: kick the spring on the first frame of DROP only, re-arm once it ends
        if( night.state == Night.DROP && !seenDrop ) { 1 => seenDrop; gust.v + 1.2 => gust.v; }
        if( night.state != Night.DROP ) 0 => seenDrop;
        gust.step( dt ) => float g;
        // breeze: each fold on its own phase. gust: the outer folds (higher i)
        // swing furthest, like cloth that's only fixed at the rod
        for( 0 => int c; c < 2; c++ )
            for( 0 => int i; i < NF; i++ )
                fold[c][i].rotZ( 0.006 * Math.sin( t * 0.6 + i * 0.9 + c * 2 ) + 0.02 * g * (i + 1) / NF );
        Col.mix( Col.hex( 0x2b1422 ), Col.hex( 0x8a5a6e ), dawnAmt ) * (1 - 0.8 * breakAmt) => vec3 c0;
        Col.mix( Col.hex( 0x3c1d2f ), Col.hex( 0xa06c80 ), dawnAmt ) * (1 - 0.8 * breakAmt) => vec3 c1;
        if( night.catnip > 0 ) { c0 * 1.5 => c0; c1 * 1.5 => c1; }
        mCloth[0].color( c0 ); mCloth[1].color( c1 );
        mClothEdge.color( Col.mix( Col.hex( 0x5a3550 ), Col.hex( 0xf0c0c8 ), dawnAmt ) * (1 - breakAmt) );
        mTie.color( Col.hex( 0x6b4a2a ) * (1 - 0.8 * breakAmt) );
        mRod.color( Col.mix( Col.hex( 0x1c1418 ), Col.hex( 0x3a2a2a ), dawnAmt ) );
        loc.text( clockface() );
        if( xmas )
        {
            // the garland hangs where the title usually sits: drop the words below it
            title.posY( 4.05 ); loc.posY( 3.8 );
            (1 - dawnAmt * 0.6) * (1 - breakAmt) => float on;
            mTree.color( Col.mix( Col.hex( 0x0d2a1b ), Col.hex( 0x3e6a52 ), dawnAmt ) * (1 - breakAmt) );
            mGarland.color( Col.hex( 0x17402a ) );
            for( 0 => int g; g < 3; g++ ) { swag[g].color( Col.mix( Col.hex( 0x143a26 ), Col.hex( 0x4e7d5e ), dawnAmt ) ); swagHi[g].color( Col.hex( 0x2a5c3e ) * (1 + 0.5 * dawnAmt) ); }
            // fairy lights twinkle; the star and the bauble glints follow the bells
            // bellGlow is the siamese's envelope, so the lights flash on each bell hit
            for( 0 => int i; i < 36; i++ ) mTL[i].color( Col.hex( 0xffe2a8 ) * (0.25 + 0.25 * Math.sin( t * 2.2 + tlPh[i] ) + 0.5 * bellGlow) * on );
            for( 0 => int i; i < 18; i++ ) mOrn[i].color( ornCol[i] * (0.32 + 0.3 * bellGlow) * on );
            // up to 2.4x: an HDR value, so the star blooms on a bell
            mTopStar.color( Col.hex( 0xf2c14e ) * (0.8 + 1.6 * bellGlow) * (1 - breakAmt) );
            // garland bulbs breathe with the chords
            for( 0 => int i; i < 30; i++ ) mBulb[i].color( bulbCol[i] * (0.28 + 0.55 * chordGlow + 0.08 * Math.sin( t * 3 + i )) * on );
            for( 0 => int i; i < 5; i++ )
            {
                swing[i].step( dt ) => float a;
                // a random nudge about 0.3 times a second (frame-rate independent), like a draught
                if( Math.random2f( 0, 1 ) < dt * 0.3 ) swing[i].v + Math.random2f( -0.4, 0.4 ) => swing[i].v;
                bauble[i].rotZ( a * 0.25 );
                mBauble[i].color( baubleCol[i] * (0.4 + 0.25 * chordGlow) * (1 - breakAmt * 0.8) * (1 + 0.6 * dawnAmt) );
            }
        }

        // catnip plant sways; glows while active, brightens on hover
        // sway grows 5x on catnip. the added 0x58ff8a * 1.2 green is above 1.0, so the plant blooms
        for( 0 => int i; i < 5; i++ ) leaves[i].rotZ( (i - 2) * 0.38 + 0.06 * Math.sin( t * 1.7 + i ) * (1 + 4 * catAmt) );
        mLeaf.color( Col.hex( 0x1d3a24 ) * (1 + 0.8 * plantHover) + Col.hex( 0x58ff8a ) * catAmt * 1.2 );

        // laser dot
        // red at 9.0 is far above the bloom threshold, so the dot gets a hot halo.
        // hidden by scaling to 0, so it stays in the scene graph
        if( night.laserOn ) { laser.pos( @(night.laserPos.x, night.laserPos.y, 1.0) ); mLaser.color( @(9, 0.25, 0.3) ); laser.sca( 1 + 0.15 * Math.sin( t * 30 ) ); }
        else laser.sca( 0 );

        // words
        // pale ink on the night sky, near-black ink once the dawn sky is light
        dawnAmt => float dw;
        Col.mix( @(0.42, 0.44, 0.62), @(0.06, 0.05, 0.1), dw ) => vec3 ink;
        counter.color( @(ink.x, ink.y, ink.z, 0.9) );
        title.color( @(ink.x, ink.y, ink.z, 0.55 * (1 - breakAmt)) );
        loc.color( @(ink.x, ink.y, ink.z, 0.4 * (1 - breakAmt)) );
        hintT - dt => hintT;
        hint.color( @(ink.x, ink.y, ink.z, 0.8 * Ease.clamp( hintT, 0, 1 ) * (1 - breakAmt)) );
        toastT - dt => toastT;
        Col.mix( Col.hex( 0xffc56b ), @(0.12, 0.05, 0.08), dw ) => vec3 amber;
        toast.color( @(amber.x, amber.y, amber.z, Ease.clamp( toastT, 0, 1 )) );
        // chord names stay built but invisible
        chordText.color( @(ink.x, ink.y, ink.z, 0.0) );
        if( showHelp )
        {
            plate.pos( @(0, 0.3, 2.0) ).sca( @(9.4, 5.6, 1) );
            helpBox.color( @(0.78, 0.78, 0.9, 1) );
        }
        else { plate.sca( @(0, 0, 1) ); helpBox.color( @(0, 0, 0, 0) ); }
    }
}
