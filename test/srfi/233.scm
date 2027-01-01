;;; Tests for SRFI 233
;;;
;;; The accumulator and generator tests follow those of the sample implementation
;;; by Arvydas Silanskas, with the results the published text asks for. [cco]

(import (scheme base) (srfi 233))
(include "test.scm")

(test-begin "srfi-233")

(define (read-all str . opts)
  (let ((next (apply make-ini-file-generator (open-input-string str) opts)))
    (let loop ((res '()))
      (let ((x (next)))
        (if (eof-object? x) (reverse res) (loop (cons x res)))))))

(define (write-all items . opts)
  (let* ((port (open-output-string))
         (acc (apply make-ini-file-accumulator port opts)))
    (for-each acc items)
    (get-output-string port)))

(test-group "make-ini-file-accumulator"
  (test "key1=value1\n; test comment\n[section]\nkey2=value2\n"
    (write-all '((#f key1 "value1") "test comment" (section key2 "value2"))))
  (test "key1-value1\n# test comment\n[section]\nkey2-value2\n"
    (write-all '((#f key1 "value1") "test comment" (section key2 "value2"))
               #\- #\#))
  (test "[a]\nk=v\nl=w\n[b]\nk=v\n[a]\nm\n"
    (write-all '((a k "v") (a l "w") (b k "v") (a m #f))))
  (test "[]\nk=\n" (write-all '((|| k ""))))
  (test #t (eof-object? ((make-ini-file-accumulator (open-output-string)) (eof-object))))
  (test-error (write-all '((a k "v") (#f k "v"))))
  (test-error (write-all '((a k))))
  (test-error (write-all '((a k 1))))
  (test-error (write-all '(a))))

(test-group "make-ini-file-generator"
  (test '((#f key1 "value1")
          (section key2 "value2")
          (section2 key3 #f)
          (section2 |[key]4| #f))
    (read-all "key1 = value1\n\n; comment\n\n\n\n[section]\n\n key2 = value2\n\n[section2]\n\nkey3\n\n[key]4\n\n\n"))
  (test '((#f key1 "value1")
          (section key2 "value2")
          (section2 key3 #f)
          (section2 |[key]4| #f))
    (read-all "key1 - value1\n# comment\n\n[section]\n key2 - value2\n[section2]\nkey3\n[key]4\n"
              #\- #\#))
  ;; the example of the SRFI
  (test '((#f last_modified_date "2022-08-10")
          (other quiet "/qa")
          (install allusers "true")
          (install install.lp.fr.selected "true")
          (features remove "wcadotnet,webapplicationcontainer"))
    (read-all "; Be sure to update the following line\nlast_modified_date=2022-08-10\n[other]\nquiet=/qa\n[install]\nallusers=true\ninstall.lp.fr.selected=true\n[features]\nremove=wcadotnet,webapplicationcontainer"))
  (test '() (read-all ""))
  (test '() (read-all " \n\t\n  ; c\n;\n[s]\n"))
  ;; comments are removed from lines
  (test '((#f a "1") (s b #f) (s c ""))
    (read-all "a = 1 ; one\n[s] ; section\nb ; no value\nc= ;x=y\n"))
  (test '((#f a "1;2")) (read-all "a=1;2" #\= #\#))
  ;; whitespace is spaces and tabs
  (test '((#f a "x\ty") (s |b c| "1  2")) (read-all "\ta\t= \tx\ty\t \n \t[s]\t\n b c =1  2\n"))
  (test '((s a "1")) (read-all "[s]\r\na=1\r\n"))
  ;; only the first separator counts
  (test '((#f a "b=c=")) (read-all "a=b=c="))
  (test '((#f || "x")) (read-all "=x"))
  ;; the section name is all that is between the brackets
  (test '((| a b | k "v") (|a]b| k "v") (|| k "v") (|| |[| #f))
    (read-all "[ a b ]\nk=v\n[a]b]\nk=v\n[]\nk=v\n[\n"))
  (let ((next (make-ini-file-generator (open-input-string "a=1"))))
    (test '(#f a "1") (next))
    (test #t (eof-object? (next)))
    (test #t (eof-object? (next)))))

(test-group "round trip"
  (define data '((#f a "1") (#f b #f) (s c "") (s d "x y") (t a "=") (s a "2")))
  (test data (read-all (write-all data)))
  (test data (read-all (write-all data #\: #\#) #\: #\#)))

(test-end)
