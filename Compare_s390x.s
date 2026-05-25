// ---------------------------------------------
// 64-byte SIMD compare loop (branch-light)
// s390x Go assembly idea
//
// Goal:
//   - avoid branch per 16-byte compare
//   - compare all 64 bytes first
//   - create ONE mismatch mask
//   - do ONE branch at end
//
// VCEQB result:
//   equal byte   -> 0xFF
//   unequal byte -> 0x00
//
// VNOT converts:
//   equal byte   -> 0x00
//   unequal byte -> 0xFF
// ---------------------------------------------

Lloop64:

    // ---------------------------------
    // Load 4 x 16-byte chunks
    // ---------------------------------

    VL      0(R2), V16
    VL      0(R4), V17

    VL      16(R2), V18
    VL      16(R4), V19

    VL      32(R2), V20
    VL      32(R4), V21

    VL      48(R2), V22
    VL      48(R4), V23

    // ---------------------------------
    // Compare each 16-byte chunk
    // ---------------------------------

    // chunk0 mismatch mask
    VCEQB   V16, V17, V0
    VNOT    V0, V0

    // chunk1 mismatch mask
    VCEQB   V18, V19, V1
    VNOT    V1, V1

    // chunk2 mismatch mask
    VCEQB   V20, V21, V2
    VNOT    V2, V2

    // chunk3 mismatch mask
    VCEQB   V22, V23, V3
    VNOT    V3, V3

    // ---------------------------------
    // Merge all mismatch masks
    //
    // Any unequal byte becomes 0xFF
    // somewhere inside final V0
    // ---------------------------------

    VOR     V0, V1, V0
    VOR     V2, V3, V2
    VOR     V0, V2, V0

    // ---------------------------------
    // Check:
    // Is entire vector zero?
    //
    // zero     -> all bytes equal
    // non-zero -> mismatch exists
    // ---------------------------------

    VZERO   V31
    VCEQB   V0, V31, V4

    // if not all zero -> mismatch found
    BRC     $6, Lfound

    // advance pointers
    ADD     $64, R2
    ADD     $64, R4

    // next 64-byte block
    BRCTG   R9, Lloop64

// -------------------------------------------------
// Lfound
//
// We already know:
//   some mismatch exists in this 64B block
//
// V0 = mismatch mask for bytes 0..15
// V1 = mismatch mask for bytes 16..31
// V2 = mismatch mask for bytes 32..47
// V3 = mismatch mask for bytes 48..63
//
// mismatch byte = 0xFF
// equal byte    = 0x00
// -------------------------------------------------

Lfound:

    // -----------------------------------------
    // First determine WHICH 16-byte chunk
    // contains mismatch
    // -----------------------------------------

    VZERO      V31

    // ---------- chunk0 ----------
    VCEQB      V0, V31, V4
    BRC        $6, Lchunk0

    // ---------- chunk1 ----------
    VCEQB      V1, V31, V4
    BRC        $6, Lchunk1

    // ---------- chunk2 ----------
    VCEQB      V2, V31, V4
    BRC        $6, Lchunk2

    // else chunk3
    BR         Lchunk3


// -------------------------------------------------
// chunk0 mismatch
// -------------------------------------------------

Lchunk0:

    // Store mismatch mask
    VST        V0, 0(R15)

    MOVBZ      0(R15), R6
    CMPBNE     R6, $0, Lbyte0

    MOVBZ      1(R15), R6
    CMPBNE     R6, $0, Lbyte1

    MOVBZ      2(R15), R6
    CMPBNE     R6, $0, Lbyte2

    MOVBZ      3(R15), R6
    CMPBNE     R6, $0, Lbyte3

    // continue until byte15...


Lbyte0:
    MOVBZ      0(R2), R6
    MOVBZ      0(R4), R7
    CMPBLT     R6, R7, Lless
    BR         Lgreater

Lbyte1:
    MOVBZ      1(R2), R6
    MOVBZ      1(R4), R7
    CMPBLT     R6, R7, Lless
    BR         Lgreater

Lbyte2:
    MOVBZ      2(R2), R6
    MOVBZ      2(R4), R7
    CMPBLT     R6, R7, Lless
    BR         Lgreater

// ... continue through byte15


// -------------------------------------------------
// chunk1 mismatch
// -------------------------------------------------

Lchunk1:

    LA         16(R2), R8
    LA         16(R4), R9

    VST        V1, 0(R15)

    MOVBZ      0(R15), R6
    CMPBNE     R6, $0, Lchunk1_byte0

    // continue scan...

Lchunk1_byte0:
    MOVBZ      0(R8), R6
    MOVBZ      0(R9), R7
    CMPBLT     R6, R7, Lless
    BR         Lgreater


// -------------------------------------------------
// chunk2 mismatch
// -------------------------------------------------

Lchunk2:

    LA         32(R2), R8
    LA         32(R4), R9

    VST        V2, 0(R15)

    // same logic...


// -------------------------------------------------
// chunk3 mismatch
// -------------------------------------------------

Lchunk3:

    LA         48(R2), R8
    LA         48(R4), R9

    VST        V3, 0(R15)

    // same logic...


Lless:
    MOVD       $-1, R3
    RET

Lgreater:
    MOVD       $1, R3
    RET
