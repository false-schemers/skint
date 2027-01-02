;; SRFI 275: URIs, IRIs, and basic paths [cco]

;; The names of the sublibraries start with :275 in the SRFI.  A colon cannot be
;; in the name of a file on Windows, so they are (srfi 275 iri), (srfi 275 uri),
;; (srfi 275 normalize), (srfi 275 path), and (srfi 275 utils) here.

(define-library (srfi 275)
  (import (srfi 275 iri) (srfi 275 uri) (srfi 275 normalize) (srfi 275 path)
          (srfi 275 utils))
  (export
    string->iri string->non-relative-iri string->rfc3987-absolute-iri get-iri
    get-non-relative-iri get-rfc3987-absolute-iri empty-iri iri? relative-iri?
    non-relative-iri? rfc3987-absolute-iri? iri=? iri->string iri-scheme iri-user
    iri-host iri-port iri-authority iri-username+password iri-path iri-query
    iri-fragment update-iri-scheme update-iri-user update-iri-host update-iri-port
    update-iri-authority update-iri-path update-iri-query update-iri-fragment
    iri-path-segment-ref iri-path-segment-update char-set:iri
    char-set:iri-unreserved char-set:ucschar char-set:iri-private
    char-set:gen-delims char-set:sub-delims char-set:reserved char-set:scheme
    char-set:iri-userinfo char-set:iri-reg-name char-set:iri-segment
    char-set:iri-query char-set:iri-fragment
    string->uri string->non-relative-uri string->rfc3986-absolute-uri get-uri
    get-non-relative-uri get-rfc3986-absolute-uri empty-uri uri? relative-uri?
    non-relative-uri? rfc3986-absolute-uri? uri=? uri->string uri-scheme uri-user
    uri-host uri-port uri-authority uri-username+password uri-path uri-query
    uri-fragment update-uri-scheme update-uri-user update-uri-host update-uri-port
    update-uri-authority update-uri-path update-uri-query update-uri-fragment
    uri-path-segment-ref uri-path-segment-update char-set:uri
    char-set:uri-unreserved char-set:uri-userinfo char-set:uri-reg-name
    char-set:uri-segment char-set:uri-query char-set:uri-fragment
    iri->uri uri->iri resolve-iri relativize-iri resolve-uri relativize-uri
    normalize-iri normalize-iri-case normalize-iri-escape normalize-iri-path
    normalize-uri normalize-uri-case normalize-uri-escape normalize-uri-path
    empty-path empty-absolute-path build-path list->relative-path
    list->absolute-path string->path string->relative-path string->absolute-path
    path? path-string? relative-path? absolute-path? empty-path?
    rfc3987-path-rootless? rfc3987-path-noscheme? rfc3987-path-abempty?
    rfc3987-path-absolute? path-length path-ref path-update path=?
    remove-dot-segments merge-paths path->string path-segments char-set:path
    encode-string decode-string user-settable? host-settable? port-settable?
    path-settable?))
