;;; SRFI 112: Environment Inquiry
;;;
;;; Written for SKINT from the published text of the SRFI. [cco]
;;;
;;; Nothing is run to find out the answers: they come from the features of this
;;; SKINT, the environment variables and, on Linux, the /proc file system. What
;;; cannot be found this way is #f: that is the version of Windows, and the
;;; version and the CPU of other Unix systems. (cpu-architecture) is that of the
;;; machine on Windows and recent Linux kernels; with the older ones, it is the
;;; one SKINT was compiled for.

(define-library (srfi 112)
  (import (scheme base) (scheme file) (scheme process-context))
  (export implementation-name implementation-version
          cpu-architecture machine-name os-name os-version)

(begin

;; the value of an environment variable, or #f if there is none or it is empty
(define (variable name)
  (let ((s (get-environment-variable name)))
    (and s (not (string=? s "")) s)))

;; what proc makes of an open file, or #f if there is no way to read it
(define (from-file name open proc)
  (guard (ex (#t #f))
    (and (file-exists? name)
         (call-with-port (open name) proc))))

(define (first-line name)
  (from-file name open-input-file
    (lambda (port)
      (let ((s (read-line port)))
        (and (string? s) (not (string=? s "")) s)))))

(define (implementation-name) "SKINT")

;; the features include skint-<version>
(define (implementation-version)
  (let loop ((l (features)))
    (and (pair? l)
         (let* ((s (symbol->string (car l))) (len (string-length s)))
           (if (and (> len 6) (string=? (substring s 0 6) "skint-"))
               (substring s 6 len)
               (loop (cdr l)))))))

(cond-expand

  (windows
   (define (cpu-architecture)
     ;; the first one is there when the program is not native to the machine
     (or (variable "PROCESSOR_ARCHITEW6432")
         (variable "PROCESSOR_ARCHITECTURE")))
   (define (machine-name) (variable "COMPUTERNAME"))
   (define (os-name) "Windows")
   (define (os-version) #f))

  (linux
   (define (kernel name)
     (first-line (string-append "/proc/sys/kernel/" name)))

   ;; The architecture in the header of the running executable: byte 4 is 2 for
   ;; 64 bits, byte 5 is 2 for the big-endian order, and 18 and 19 are the machine.
   (define (executable-architecture)
     (from-file "/proc/self/exe" open-binary-input-file
       (lambda (port)
         (let* ((h (read-bytevector 20 port))
                (big? (= (bytevector-u8-ref h 5) 2))
                (code (+ (bytevector-u8-ref h (if big? 19 18))
                         (* 256 (bytevector-u8-ref h (if big? 18 19))))))
           (case code
             ((3) "i386")
             ((8) "mips")
             ((20) "ppc")
             ((21) (if big? "ppc64" "ppc64le"))
             ((22) "s390x")
             ((40) "arm")
             ((62) "x86_64")
             ((183) "aarch64")
             ((243) (if (= (bytevector-u8-ref h 4) 2) "riscv64" "riscv32"))
             ((258) "loongarch64")
             (else #f))))))

   (define (cpu-architecture) (or (kernel "arch") (executable-architecture)))
   (define (machine-name) (or (kernel "hostname") (variable "HOSTNAME")))
   (define (os-name) (or (kernel "ostype") "Linux"))
   (define (os-version)
     (let ((release (kernel "osrelease")) (version (kernel "version")))
       (if (and release version)
           (string-append release " " version)
           (or release version)))))

  (else
   (define (cpu-architecture) #f)
   (define (machine-name) (or (variable "HOSTNAME") (first-line "/etc/hostname")))
   (define (os-name) (cond-expand (macos "macOS") (unix "Unix") (else #f)))
   (define (os-version) #f)))

))
