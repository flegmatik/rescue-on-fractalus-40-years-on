; sio.inc - the scores file module (sio.s, RAM bank $29, linear $290000): entry points and the public bytes.  Included by launch_side.s,
; opt.s and sio.s (the asserts there check the layout).
;
; The data (item 9): RFSCORES.DAT (187 bytes, format 2: magic, version, the options record, the table, checksum; sio.s's header) on a
; single-density DOS 2 disk in D1: or D2: (looked for in that order; mkhof.py --disk makes one).  The VTOC / directory are never written.
;
; Entries (JSL; A8 X16 on entry, native mode; X, Y, DBR, D kept; A = the result, flags undefined):
SIO_READ   = $290000            ; X = sector (1..65535): reads it (128 bytes) from D1: into the module's sector buffer ($290200); A = error (0 ok)
SIO_WRITE  = $290004            ; X = sector: writes the buffer ($290200) to D1: with verify ('W'); A = error (0 ok)
SIO_STATUS = $290008            ; D1:'s status ('S'): A = error, the 4 status bytes at $290022
HOF_LOAD   = $29000C            ; boot (launch_side.s): looks for the file on D1:, D2:: A = the state (below); loads the settings record / the table
HOF_SAVE   = $290010            ; the options page's SAVE: finds the file again, writes the record: A = 0 saved, 1 no disk, 2 foreign (no file), 3 error
HOF_RANK   = $290014            ; H2: the row HOF_NEW would take: A = 0..9, $FF = not qualifying (score 0 / not above the lowest; a tie goes under the old entry)
HOF_INSERT = $290018            ; H2: A = the row from HOF_RANK: rows A..8 down one (row 9 lost), HOF_NEW into row A ($FF: nothing)
HOF_WRITE  = $29001C            ; H2: finds the file again, writes the table: A = 0 saved, 1 no disk, 2 foreign (no file), 3 error
;
; Public bytes: HOF_STATE = what the last find found; HOF_ERR = the last SIO error code (below); HOF_UNIT = the file's unit; HOF_TAB = the
; in-RAM Hall of Fame table (10 entries x 16 bytes, mkhof.py's seed at boot, replaced by the file's table when it is good).
HOF_STATE  = $290020            ; 0 no answer (no drive on D1: / D2:), 1 the file was loaded / saved, 2 (unused since item 9), 3 foreign (a drive
                                ; answered, no RFSCORES.DAT on it), 4 error (RFSCORES.DAT found, its content bad: magic / version / checksum)
HOF_ERR    = $290021            ; SIO error: 1 no ACK, 2 ACK was not $41 (NAK), 3 no COMPLETE, 4 COMPLETE was not 'C', 5 data timeout, 6 checksum, 7 transmit
HOF_DRV    = $290022            ; the 4 drive status bytes
HOF_UNIT   = $290026            ; 0 no file, 1 / 2 = the file is on D1: / D2: (the last find)
; item 9 step 3, the serial speed (POKEY divisor d = AUDF3, AUDF4 0; 40 = 19,200 baud).  Both bytes: 0 = none, else $80 + d (d 0..40; the
; flag lets the FujiNet's HSIO index 0 through).  The cart image has 0 in both (every session then starts at 40, as before).
HOF_DIV    = $290027            ; the HSIO divisor (the FujiNet's `$3F` index) the FujiNet loader (fuji.s) used; written by its unpacker after
                                ; the units, never by sio.s.  A session alternates between it and 40 after a silent NO ACK.
HOF_CDIV   = $290028            ; the divisor the drive last answered at: fuji.s's last one, then sio.s's after every good command; a
                                ; session starts at it (else at HOF_DIV, else at 40)
HOF_NEW    = $290030            ; H2: the entry to insert (16 bytes, the table's format: name 8, score 3 BCD, start level, reached, flags, 0, 0)
HOF_TAB    = $290100
HOF_BUF    = $290200            ; sector buffer of SIO_READ / SIO_WRITE (128 bytes; the directory sectors while a find runs)

HOF_NOANS   = 0
HOF_DISK    = 1
HOF_BLANK   = 2                 ; no longer produced (item 9: no raw-sector disks are claimed); kept so the state numbers stay
HOF_FOREIGN = 3
HOF_ERROR   = 4
