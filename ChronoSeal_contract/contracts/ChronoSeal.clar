;; ChronoSeal
;; Document timestamping service - cryptographic proof that a file existed
;; at a specific moment, anchored to Bitcoin block height.
;;
;; A user submits a SHA-256 hash (as a buff 32) of their document.
;; The contract records the submitter, the Stacks block height, the
;; Bitcoin block height at that Stacks block, and an optional label.
;; Anyone can verify a hash and retrieve its timestamp record.

;; ---------------------------------------------------------------------------
;; Constants
;; ---------------------------------------------------------------------------

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-ALREADY-STAMPED   (err u100))
(define-constant ERR-NOT-FOUND         (err u101))
(define-constant ERR-INVALID-HASH      (err u102))
(define-constant ERR-LABEL-TOO-LONG    (err u103))
(define-constant ERR-NOT-OWNER         (err u104))
(define-constant ERR-CONTRACT-PAUSED   (err u105))
(define-constant ERR-REVOKED           (err u106))

(define-constant MAX-LABEL-LEN u128)

;; ---------------------------------------------------------------------------
;; Data vars
;; ---------------------------------------------------------------------------

;; Total number of seals ever created
(define-data-var total-seals uint u0)

;; Emergency pause flag - only contract owner can toggle
(define-data-var paused bool false)

;; ---------------------------------------------------------------------------
;; Data maps
;; ---------------------------------------------------------------------------

;; Primary record: document-hash -> seal details
(define-map seals
  { doc-hash: (buff 32) }
  {
    submitter:          principal,
    stacks-height:      uint,
    bitcoin-height:     uint,
    seal-index:         uint,
    label:              (string-ascii 128),
    revoked:            bool
  }
)

;; Reverse index: seal-index -> doc-hash (for enumeration)
(define-map seal-index-to-hash
  { index: uint }
  { doc-hash: (buff 32) }
)

;; Per-user seal count
(define-map user-seal-count
  { user: principal }
  { count: uint }
)

;; ---------------------------------------------------------------------------
;; Private helpers
;; ---------------------------------------------------------------------------

(define-private (is-zero-hash (h (buff 32)))
  (is-eq h 0x0000000000000000000000000000000000000000000000000000000000000000)
)

(define-private (get-user-count (user principal))
  (default-to u0 (get count (map-get? user-seal-count { user: user })))
)

;; ---------------------------------------------------------------------------
;; Public functions
;; ---------------------------------------------------------------------------

;; stamp
;; Submit a document hash to be permanently timestamped on-chain.
;;
;; Parameters:
;;   doc-hash  - 32-byte SHA-256 digest of the document
;;   label     - optional human-readable note (max 128 ASCII chars)
;;
;; Returns the seal-index assigned to this record.
(define-public (stamp (doc-hash (buff 32)) (label (string-ascii 128)))
  (let
    (
      (caller      tx-sender)
      (s-height    stacks-block-height)
      (b-height    burn-block-height)
      (next-index  (+ (var-get total-seals) u1))
    )
    ;; Guard: contract must not be paused
    (asserts! (not (var-get paused)) ERR-CONTRACT-PAUSED)
    ;; Guard: reject zero hash (common mistake / sentinel value)
    (asserts! (not (is-zero-hash doc-hash)) ERR-INVALID-HASH)
    ;; Guard: hash must not already exist
    (asserts! (is-none (map-get? seals { doc-hash: doc-hash })) ERR-ALREADY-STAMPED)

    ;; Write primary seal record
    (map-set seals
      { doc-hash: doc-hash }
      {
        submitter:      caller,
        stacks-height:  s-height,
        bitcoin-height: b-height,
        seal-index:     next-index,
        label:          label,
        revoked:        false
      }
    )
    ;; Write reverse index
    (map-set seal-index-to-hash
      { index: next-index }
      { doc-hash: doc-hash }
    )
    ;; Update global counter
    (var-set total-seals next-index)
    ;; Update per-user counter
    (map-set user-seal-count
      { user: caller }
      { count: (+ (get-user-count caller) u1) }
    )
    (ok next-index)
  )
)

;; revoke
;; Mark a seal as revoked. Only the original submitter may revoke their seal.
;; Revocation does NOT delete the record - the timestamp proof is preserved
;; forever. Revocation simply signals that the submitter wishes to disassociate
;; themselves from the document (e.g. erroneous submission).
(define-public (revoke (doc-hash (buff 32)))
  (let
    (
      (record (unwrap! (map-get? seals { doc-hash: doc-hash }) ERR-NOT-FOUND))
    )
    (asserts! (not (var-get paused)) ERR-CONTRACT-PAUSED)
    (asserts! (is-eq tx-sender (get submitter record)) ERR-NOT-OWNER)
    (map-set seals
      { doc-hash: doc-hash }
      (merge record { revoked: true })
    )
    (ok true)
  )
)

;; set-paused
;; Emergency circuit-breaker. Only callable by contract owner.
(define-public (set-paused (new-state bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (var-set paused new-state)
    (ok new-state)
  )
)

;; ---------------------------------------------------------------------------
;; Read-only functions
;; ---------------------------------------------------------------------------

;; get-seal
;; Retrieve the full timestamp record for a given document hash.
(define-read-only (get-seal (doc-hash (buff 32)))
  (map-get? seals { doc-hash: doc-hash })
)

;; verify
;; Convenience wrapper: returns (ok <record>) when the hash exists and
;; has NOT been revoked. Returns ERR-NOT-FOUND if unknown, or
;; ERR-REVOKED if the seal exists but was revoked by the submitter.
(define-read-only (verify (doc-hash (buff 32)))
  (let
    (
      (record (unwrap! (map-get? seals { doc-hash: doc-hash }) ERR-NOT-FOUND))
    )
    (asserts! (not (get revoked record)) ERR-REVOKED)
    (ok record)
  )
)

;; get-seal-by-index
;; Look up a seal record by its sequential index.
(define-read-only (get-seal-by-index (index uint))
  (match (map-get? seal-index-to-hash { index: index })
    entry (map-get? seals { doc-hash: (get doc-hash entry) })
    none
  )
)

;; get-total-seals
;; Return the total number of seals ever created.
(define-read-only (get-total-seals)
  (var-get total-seals)
)

;; get-user-seal-count
;; Return how many seals a given principal has submitted.
(define-read-only (get-user-seal-count (user principal))
  (get-user-count user)
)

;; is-stamped
;; Quick boolean check: has this hash been stamped?
(define-read-only (is-stamped (doc-hash (buff 32)))
  (is-some (map-get? seals { doc-hash: doc-hash }))
)

;; is-paused
;; Check whether the contract is currently paused.
(define-read-only (is-paused)
  (var-get paused)
)

;; get-contract-owner
;; Return the deployer / owner principal.
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)
