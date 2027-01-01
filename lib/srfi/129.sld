;;; SRFI 129: Titlecase procedures
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; Without full Unicode no character is a titlecase one, char-titlecase is
;;; char-upcase, and string-titlecase replaces each character with one character.
;;; With it, string-titlecase also replaces characters with several ones and has the
;;; two forms of the Greek small sigma, unlike string-upcase and string-downcase of
;;; SKINT, which go character by character.

(define-library (srfi 129)
  (import (scheme base) (scheme char))
  (export char-title-case? char-titlecase string-titlecase)

(begin

(define (cased? char)
  (or (char-upper-case? char) (char-lower-case? char) (char-title-case? char)))

;; A list of characters is made from the end of the string, so that what becomes of
;; a character can depend on those that follow: title and lower get the character, the
;; index of the next one, and the list for the rest, and add to the list.
(define (string-titlecase string)
  (let loop ((i (- (string-length string) 1)) (chars '()))
    (if (< i 0)
        (list->string chars)
        (let ((char (string-ref string i)))
          (loop (- i 1)
                (if (and (> i 0) (cased? (string-ref string (- i 1))))
                    (lower char string (+ i 1) chars)
                    (title char chars))))))))

(cond-expand
 (full-unicode
  (begin

  (define (char-title-case? char)
    (let ((c (char->integer char)))
      (cond ((< c #x1F88) (and (memv c '(#x1C5 #x1C8 #x1CB #x1F2)) #t))
            ((< c #x1FB0) (>= (modulo c 16) 8)) ; 1F88-F, 1F98-F, 1FA8-F
            (else (and (memv c '(#x1FBC #x1FCC #x1FFC)) #t)))))

  ;; it is not the uppercase equivalent for the four letters that stand for two, and
  ;; for the Georgian ones, which are not capitalized in titles
  (define (char-titlecase char)
    (let ((c (char->integer char)))
      (cond ((< c #x1C4) (char-upcase char))
            ((<= c #x1CC) (integer->char (+ #x1C5 (* 3 (quotient (- c #x1C4) 3)))))
            ((<= #x1F1 c #x1F3) (integer->char #x1F2))
            ((<= #x10D0 c #x10FF) char)
            (else (char-upcase char)))))

  ;; from SpecialCasing.txt of Unicode: characters whose titlecase mapping is several
  ;; characters
  (define title-mappings
    '((#xDF #x53 #x73) (#x149 #x2BC #x4E) (#x1F0 #x4A #x30C) (#x390 #x399 #x308 #x301)
      (#x3B0 #x3A5 #x308 #x301) (#x587 #x535 #x582) (#x1E96 #x48 #x331)
      (#x1E97 #x54 #x308) (#x1E98 #x57 #x30A) (#x1E99 #x59 #x30A) (#x1E9A #x41 #x2BE)
      (#x1F50 #x3A5 #x313) (#x1F52 #x3A5 #x313 #x300) (#x1F54 #x3A5 #x313 #x301)
      (#x1F56 #x3A5 #x313 #x342) (#x1FB2 #x1FBA #x345) (#x1FB4 #x386 #x345)
      (#x1FB6 #x391 #x342) (#x1FB7 #x391 #x342 #x345) (#x1FC2 #x1FCA #x345)
      (#x1FC4 #x389 #x345) (#x1FC6 #x397 #x342) (#x1FC7 #x397 #x342 #x345)
      (#x1FD2 #x399 #x308 #x300) (#x1FD3 #x399 #x308 #x301) (#x1FD6 #x399 #x342)
      (#x1FD7 #x399 #x308 #x342) (#x1FE2 #x3A5 #x308 #x300) (#x1FE3 #x3A5 #x308 #x301)
      (#x1FE4 #x3A1 #x313) (#x1FE6 #x3A5 #x342) (#x1FE7 #x3A5 #x308 #x342)
      (#x1FF2 #x1FFA #x345) (#x1FF4 #x38F #x345) (#x1FF6 #x3A9 #x342)
      (#x1FF7 #x3A9 #x342 #x345) (#xFB00 #x46 #x66) (#xFB01 #x46 #x69)
      (#xFB02 #x46 #x6C) (#xFB03 #x46 #x66 #x69) (#xFB04 #x46 #x66 #x6C)
      (#xFB05 #x53 #x74) (#xFB06 #x53 #x74) (#xFB13 #x544 #x576) (#xFB14 #x544 #x565)
      (#xFB15 #x544 #x56B) (#xFB16 #x54E #x576) (#xFB17 #x544 #x56D)))

  (define (title char chars)
    (let ((c (char->integer char)))
      (cond ((and (>= c #xDF) (assv c title-mappings)) =>
             (lambda (mapping) (append (map integer->char (cdr mapping)) chars)))
            (else (cons (char-titlecase char) chars)))))

  ;; the character before this one is a cased one
  (define (lower char string next chars)
    (let ((c (char->integer char)))
      (cond ((= c #x130) (cons #\i (cons (integer->char #x307) chars)))
            ((and (= c #x3A3) (word-ends? string next))
             (cons (integer->char #x3C2) chars))
            (else (cons (char-downcase char) chars)))))

  ;; true if no cased character follows, not counting the case-ignorable ones
  (define (word-ends? string next)
    (let loop ((i next))
      (or (= i (string-length string))
          (let ((char (string-ref string i)))
            (if (case-ignorable? char)
                (loop (+ i 1))
                (not (cased? char)))))))

  (define (case-ignorable? char)
    (let ((c (char->integer char)))
      ;; c is in the table or between two elements; lo is the index of the lower one
      (let loop ((lo -1) (hi (vector-length case-ignorable)))
        (if (= (+ lo 1) hi)
            (even? lo)
            (let ((mid (quotient (+ lo hi) 2)))
              (if (< c (vector-ref case-ignorable mid))
                  (loop lo mid)
                  (loop mid hi)))))))

  ;; the property Case_Ignorable of Unicode 16: the first character of a range that
  ;; has it, the first one after the range, and so on
  (define case-ignorable '#(
    #x27 #x28 #x2E #x2F #x3A #x3B #x5E #x5F #x60 #x61 #xA8 #xA9 #xAD #xAE #xAF #xB0
    #xB4 #xB5 #xB7 #xB9 #x2B0 #x370 #x374 #x376 #x37A #x37B #x384 #x386 #x387 #x388
    #x483 #x48A #x559 #x55A #x55F #x560 #x591 #x5BE #x5BF #x5C0 #x5C1 #x5C3 #x5C4
    #x5C6 #x5C7 #x5C8 #x5F4 #x5F5 #x600 #x606 #x610 #x61B #x61C #x61D #x640 #x641
    #x64B #x660 #x670 #x671 #x6D6 #x6DE #x6DF #x6E9 #x6EA #x6EE #x70F #x710 #x711
    #x712 #x730 #x74B #x7A6 #x7B1 #x7EB #x7F6 #x7FA #x7FB #x7FD #x7FE #x816 #x82E
    #x859 #x85C #x888 #x889 #x890 #x892 #x897 #x8A0 #x8C9 #x903 #x93A #x93B #x93C
    #x93D #x941 #x949 #x94D #x94E #x951 #x958 #x962 #x964 #x971 #x972 #x981 #x982
    #x9BC #x9BD #x9C1 #x9C5 #x9CD #x9CE #x9E2 #x9E4 #x9FE #x9FF #xA01 #xA03 #xA3C
    #xA3D #xA41 #xA43 #xA47 #xA49 #xA4B #xA4E #xA51 #xA52 #xA70 #xA72 #xA75 #xA76
    #xA81 #xA83 #xABC #xABD #xAC1 #xAC6 #xAC7 #xAC9 #xACD #xACE #xAE2 #xAE4 #xAFA
    #xB00 #xB01 #xB02 #xB3C #xB3D #xB3F #xB40 #xB41 #xB45 #xB4D #xB4E #xB55 #xB57
    #xB62 #xB64 #xB82 #xB83 #xBC0 #xBC1 #xBCD #xBCE #xC00 #xC01 #xC04 #xC05 #xC3C
    #xC3D #xC3E #xC41 #xC46 #xC49 #xC4A #xC4E #xC55 #xC57 #xC62 #xC64 #xC81 #xC82
    #xCBC #xCBD #xCBF #xCC0 #xCC6 #xCC7 #xCCC #xCCE #xCE2 #xCE4 #xD00 #xD02 #xD3B
    #xD3D #xD41 #xD45 #xD4D #xD4E #xD62 #xD64 #xD81 #xD82 #xDCA #xDCB #xDD2 #xDD5
    #xDD6 #xDD7 #xE31 #xE32 #xE34 #xE3B #xE46 #xE4F #xEB1 #xEB2 #xEB4 #xEBD #xEC6
    #xEC7 #xEC8 #xECF #xF18 #xF1A #xF35 #xF36 #xF37 #xF38 #xF39 #xF3A #xF71 #xF7F
    #xF80 #xF85 #xF86 #xF88 #xF8D #xF98 #xF99 #xFBD #xFC6 #xFC7 #x102D #x1031 #x1032
    #x1038 #x1039 #x103B #x103D #x103F #x1058 #x105A #x105E #x1061 #x1071 #x1075
    #x1082 #x1083 #x1085 #x1087 #x108D #x108E #x109D #x109E #x10FC #x10FD #x135D
    #x1360 #x1712 #x1715 #x1732 #x1734 #x1752 #x1754 #x1772 #x1774 #x17B4 #x17B6
    #x17B7 #x17BE #x17C6 #x17C7 #x17C9 #x17D4 #x17D7 #x17D8 #x17DD #x17DE #x180B
    #x1810 #x1843 #x1844 #x1885 #x1887 #x18A9 #x18AA #x1920 #x1923 #x1927 #x1929
    #x1932 #x1933 #x1939 #x193C #x1A17 #x1A19 #x1A1B #x1A1C #x1A56 #x1A57 #x1A58
    #x1A5F #x1A60 #x1A61 #x1A62 #x1A63 #x1A65 #x1A6D #x1A73 #x1A7D #x1A7F #x1A80
    #x1AA7 #x1AA8 #x1AB0 #x1ACF #x1B00 #x1B04 #x1B34 #x1B35 #x1B36 #x1B3B #x1B3C
    #x1B3D #x1B42 #x1B43 #x1B6B #x1B74 #x1B80 #x1B82 #x1BA2 #x1BA6 #x1BA8 #x1BAA
    #x1BAB #x1BAE #x1BE6 #x1BE7 #x1BE8 #x1BEA #x1BED #x1BEE #x1BEF #x1BF2 #x1C2C
    #x1C34 #x1C36 #x1C38 #x1C78 #x1C7E #x1CD0 #x1CD3 #x1CD4 #x1CE1 #x1CE2 #x1CE9
    #x1CED #x1CEE #x1CF4 #x1CF5 #x1CF8 #x1CFA #x1D2C #x1D6B #x1D78 #x1D79 #x1D9B
    #x1E00 #x1FBD #x1FBE #x1FBF #x1FC2 #x1FCD #x1FD0 #x1FDD #x1FE0 #x1FED #x1FF0
    #x1FFD #x1FFF #x200B #x2010 #x2018 #x201A #x2024 #x2025 #x2027 #x2028 #x202A
    #x202F #x2060 #x2065 #x2066 #x2070 #x2071 #x2072 #x207F #x2080 #x2090 #x209D
    #x20D0 #x20F1 #x2C7C #x2C7E #x2CEF #x2CF2 #x2D6F #x2D70 #x2D7F #x2D80 #x2DE0
    #x2E00 #x2E2F #x2E30 #x3005 #x3006 #x302A #x302E #x3031 #x3036 #x303B #x303C
    #x3099 #x309F #x30FC #x30FF #xA015 #xA016 #xA4F8 #xA4FE #xA60C #xA60D #xA66F
    #xA673 #xA674 #xA67E #xA67F #xA680 #xA69C #xA6A0 #xA6F0 #xA6F2 #xA700 #xA722
    #xA770 #xA771 #xA788 #xA78B #xA7F2 #xA7F5 #xA7F8 #xA7FA #xA802 #xA803 #xA806
    #xA807 #xA80B #xA80C #xA825 #xA827 #xA82C #xA82D #xA8C4 #xA8C6 #xA8E0 #xA8F2
    #xA8FF #xA900 #xA926 #xA92E #xA947 #xA952 #xA980 #xA983 #xA9B3 #xA9B4 #xA9B6
    #xA9BA #xA9BC #xA9BE #xA9CF #xA9D0 #xA9E5 #xA9E7 #xAA29 #xAA2F #xAA31 #xAA33
    #xAA35 #xAA37 #xAA43 #xAA44 #xAA4C #xAA4D #xAA70 #xAA71 #xAA7C #xAA7D #xAAB0
    #xAAB1 #xAAB2 #xAAB5 #xAAB7 #xAAB9 #xAABE #xAAC0 #xAAC1 #xAAC2 #xAADD #xAADE
    #xAAEC #xAAEE #xAAF3 #xAAF5 #xAAF6 #xAAF7 #xAB5B #xAB60 #xAB69 #xAB6C #xABE5
    #xABE6 #xABE8 #xABE9 #xABED #xABEE #xFB1E #xFB1F #xFBB2 #xFBC3 #xFE00 #xFE10
    #xFE13 #xFE14 #xFE20 #xFE30 #xFE52 #xFE53 #xFE55 #xFE56 #xFEFF #xFF00 #xFF07
    #xFF08 #xFF0E #xFF0F #xFF1A #xFF1B #xFF3E #xFF3F #xFF40 #xFF41 #xFF70 #xFF71
    #xFF9E #xFFA0 #xFFE3 #xFFE4 #xFFF9 #xFFFC #x101FD #x101FE #x102E0 #x102E1
    #x10376 #x1037B #x10780 #x10786 #x10787 #x107B1 #x107B2 #x107BB #x10A01 #x10A04
    #x10A05 #x10A07 #x10A0C #x10A10 #x10A38 #x10A3B #x10A3F #x10A40 #x10AE5 #x10AE7
    #x10D24 #x10D28 #x10D4E #x10D4F #x10D69 #x10D6E #x10D6F #x10D70 #x10EAB #x10EAD
    #x10EFC #x10F00 #x10F46 #x10F51 #x10F82 #x10F86 #x11001 #x11002 #x11038 #x11047
    #x11070 #x11071 #x11073 #x11075 #x1107F #x11082 #x110B3 #x110B7 #x110B9 #x110BB
    #x110BD #x110BE #x110C2 #x110C3 #x110CD #x110CE #x11100 #x11103 #x11127 #x1112C
    #x1112D #x11135 #x11173 #x11174 #x11180 #x11182 #x111B6 #x111BF #x111C9 #x111CD
    #x111CF #x111D0 #x1122F #x11232 #x11234 #x11235 #x11236 #x11238 #x1123E #x1123F
    #x11241 #x11242 #x112DF #x112E0 #x112E3 #x112EB #x11300 #x11302 #x1133B #x1133D
    #x11340 #x11341 #x11366 #x1136D #x11370 #x11375 #x113BB #x113C1 #x113CE #x113CF
    #x113D0 #x113D1 #x113D2 #x113D3 #x113E1 #x113E3 #x11438 #x11440 #x11442 #x11445
    #x11446 #x11447 #x1145E #x1145F #x114B3 #x114B9 #x114BA #x114BB #x114BF #x114C1
    #x114C2 #x114C4 #x115B2 #x115B6 #x115BC #x115BE #x115BF #x115C1 #x115DC #x115DE
    #x11633 #x1163B #x1163D #x1163E #x1163F #x11641 #x116AB #x116AC #x116AD #x116AE
    #x116B0 #x116B6 #x116B7 #x116B8 #x1171D #x1171E #x1171F #x11720 #x11722 #x11726
    #x11727 #x1172C #x1182F #x11838 #x11839 #x1183B #x1193B #x1193D #x1193E #x1193F
    #x11943 #x11944 #x119D4 #x119D8 #x119DA #x119DC #x119E0 #x119E1 #x11A01 #x11A0B
    #x11A33 #x11A39 #x11A3B #x11A3F #x11A47 #x11A48 #x11A51 #x11A57 #x11A59 #x11A5C
    #x11A8A #x11A97 #x11A98 #x11A9A #x11C30 #x11C37 #x11C38 #x11C3E #x11C3F #x11C40
    #x11C92 #x11CA8 #x11CAA #x11CB1 #x11CB2 #x11CB4 #x11CB5 #x11CB7 #x11D31 #x11D37
    #x11D3A #x11D3B #x11D3C #x11D3E #x11D3F #x11D46 #x11D47 #x11D48 #x11D90 #x11D92
    #x11D95 #x11D96 #x11D97 #x11D98 #x11EF3 #x11EF5 #x11F00 #x11F02 #x11F36 #x11F3B
    #x11F40 #x11F41 #x11F42 #x11F43 #x11F5A #x11F5B #x13430 #x13441 #x13447 #x13456
    #x1611E #x1612A #x1612D #x16130 #x16AF0 #x16AF5 #x16B30 #x16B37 #x16B40 #x16B44
    #x16D40 #x16D43 #x16D6B #x16D6D #x16F4F #x16F50 #x16F8F #x16FA0 #x16FE0 #x16FE2
    #x16FE3 #x16FE5 #x1AFF0 #x1AFF4 #x1AFF5 #x1AFFC #x1AFFD #x1AFFF #x1BC9D #x1BC9F
    #x1BCA0 #x1BCA4 #x1CF00 #x1CF2E #x1CF30 #x1CF47 #x1D167 #x1D16A #x1D173 #x1D183
    #x1D185 #x1D18C #x1D1AA #x1D1AE #x1D242 #x1D245 #x1DA00 #x1DA37 #x1DA3B #x1DA6D
    #x1DA75 #x1DA76 #x1DA84 #x1DA85 #x1DA9B #x1DAA0 #x1DAA1 #x1DAB0 #x1E000 #x1E007
    #x1E008 #x1E019 #x1E01B #x1E022 #x1E023 #x1E025 #x1E026 #x1E02B #x1E030 #x1E06E
    #x1E08F #x1E090 #x1E130 #x1E13E #x1E2AE #x1E2AF #x1E2EC #x1E2F0 #x1E4EB #x1E4F0
    #x1E5EE #x1E5F0 #x1E8D0 #x1E8D7 #x1E944 #x1E94C #x1F3FB #x1F400 #xE0001 #xE0002
    #xE0020 #xE0080 #xE0100 #xE01F0))

  ))
 (else
  (begin

  (define (char-title-case? char)
    (if (char? char) #f (error "char-title-case?: not a character" char)))
  (define char-titlecase char-upcase)
  (define (title char chars) (cons (char-upcase char) chars))
  (define (lower char string next chars) (cons (char-downcase char) chars))

  )))

)
