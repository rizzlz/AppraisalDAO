;; title: AppraisalDAO
;; version: 1.0.0
;; summary: On-chain property valuation arbitration with expert validators and evidence submission for taxation disputes
;; description:
;;   AppraisalDAO allows property owners to submit valuation disputes against tax assessments.
;;   Expert validators are registered and can submit appraisals with supporting evidence.
;;   A quorum of validator appraisals resolves a dispute and determines the final valuation.

;; -------------------------------------------------------
;; Constants
;; -------------------------------------------------------

;; Contract owner / admin
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-OWNER             (err u100))
(define-constant ERR-ALREADY-VALIDATOR     (err u101))
(define-constant ERR-NOT-VALIDATOR         (err u102))
(define-constant ERR-DISPUTE-NOT-FOUND     (err u103))
(define-constant ERR-DISPUTE-CLOSED        (err u104))
(define-constant ERR-ALREADY-APPRAISED     (err u105))
(define-constant ERR-INVALID-VALUE         (err u106))
(define-constant ERR-NOT-DISPUTE-OWNER     (err u107))
(define-constant ERR-QUORUM-NOT-MET        (err u108))
(define-constant ERR-DISPUTE-ALREADY-OPEN  (err u109))
(define-constant ERR-INVALID-STRING        (err u110))
(define-constant ERR-VALIDATOR-INACTIVE    (err u111))
(define-constant ERR-DISPUTE-ALREADY-RESOLVED (err u112))

;; Dispute states
(define-constant STATUS-OPEN     u1)
(define-constant STATUS-RESOLVED u2)
(define-constant STATUS-CLOSED   u3)

;; Quorum: minimum number of validator appraisals required to resolve a dispute
(define-constant QUORUM u3)

;; Maximum evidence string length (ascii 256)
(define-constant MAX-EVIDENCE-LEN u256)

;; -------------------------------------------------------
;; Data Variables
;; -------------------------------------------------------

;; Auto-incrementing IDs
(define-data-var next-dispute-id    uint u1)
(define-data-var next-validator-id  uint u1)

;; Total active validators
(define-data-var total-validators   uint u0)

;; -------------------------------------------------------
;; Data Maps
;; -------------------------------------------------------

;; Registered expert validators
;; key: validator principal
(define-map validators
  { validator: principal }
  {
    id:         uint,
    name:       (string-ascii 64),
    active:     bool,
    appraisal-count: uint,
    registered-at: uint          ;; block height
  }
)

;; Property valuation disputes
;; key: dispute-id
(define-map disputes
  { dispute-id: uint }
  {
    owner:             principal,   ;; who filed the dispute
    property-id:       (string-ascii 64),  ;; unique property identifier (e.g. parcel number)
    assessed-value:    uint,        ;; tax authority's assessed value (in micro-STX or agreed unit)
    owner-estimate:    uint,        ;; property owner's claimed fair value
    evidence-uri:      (string-ascii 256), ;; IPFS / URL to supporting documents
    status:            uint,        ;; STATUS-OPEN | STATUS-RESOLVED | STATUS-CLOSED
    appraisal-count:   uint,        ;; number of validator appraisals submitted
    final-value:       uint,        ;; averaged final appraisal value (set on resolution)
    created-at:        uint,        ;; block height
    resolved-at:       uint         ;; block height (0 if not resolved)
  }
)

;; Appraisals submitted by validators on disputes
;; key: (dispute-id, validator)
(define-map appraisals
  { dispute-id: uint, validator: principal }
  {
    appraised-value:  uint,
    evidence-uri:     (string-ascii 256),
    submitted-at:     uint          ;; block height
  }
)

;; Running sum of all appraised values for a dispute (for averaging)
(define-map dispute-value-sum
  { dispute-id: uint }
  { total: uint }
)

;; -------------------------------------------------------
;; Private Helpers
;; -------------------------------------------------------

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (validator-exists (who principal))
  (is-some (map-get? validators { validator: who }))
)

(define-private (get-validator-active (who principal))
  (match (map-get? validators { validator: who })
    entry (get active entry)
    false
  )
)

(define-private (dispute-exists (dispute-id uint))
  (is-some (map-get? disputes { dispute-id: dispute-id }))
)

(define-private (get-dispute-status (dispute-id uint))
  (match (map-get? disputes { dispute-id: dispute-id })
    d (get status d)
    u0
  )
)

;; Increment the running sum for a dispute and return new total
(define-private (add-to-value-sum (dispute-id uint) (value uint))
  (let
    (
      (current (default-to { total: u0 }
                  (map-get? dispute-value-sum { dispute-id: dispute-id })))
      (new-total (+ (get total current) value))
    )
    (map-set dispute-value-sum { dispute-id: dispute-id } { total: new-total })
    new-total
  )
)

;; Integer division for averaging
(define-private (safe-div (numerator uint) (denominator uint))
  (if (is-eq denominator u0)
    u0
    (/ numerator denominator)
  )
)

;; -------------------------------------------------------
;; Public Functions - Admin
;; -------------------------------------------------------

;; Register a new expert validator (admin only)
(define-public (register-validator
    (who principal)
    (name (string-ascii 64)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (not (validator-exists who)) ERR-ALREADY-VALIDATOR)
    (asserts! (> (len name) u0) ERR-INVALID-STRING)
    (map-set validators
      { validator: who }
      {
        id:              (var-get next-validator-id),
        name:            name,
        active:          true,
        appraisal-count: u0,
        registered-at:   stacks-block-height
      }
    )
    (var-set next-validator-id  (+ (var-get next-validator-id)  u1))
    (var-set total-validators   (+ (var-get total-validators)   u1))
    (ok true)
  )
)

;; Deactivate a validator (admin only)
(define-public (deactivate-validator (who principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (validator-exists who) ERR-NOT-VALIDATOR)
    (let
      (
        (v (unwrap-panic (map-get? validators { validator: who })))
      )
      (map-set validators
        { validator: who }
        (merge v { active: false })
      )
      (var-set total-validators (- (var-get total-validators) u1))
      (ok true)
    )
  )
)

;; Reactivate a previously deactivated validator (admin only)
(define-public (reactivate-validator (who principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (validator-exists who) ERR-NOT-VALIDATOR)
    (let
      (
        (v (unwrap-panic (map-get? validators { validator: who })))
      )
      (map-set validators
        { validator: who }
        (merge v { active: true })
      )
      (var-set total-validators (+ (var-get total-validators) u1))
      (ok true)
    )
  )
)

;; Admin can forcibly close a dispute (e.g. fraud / invalid submission)
(define-public (admin-close-dispute (dispute-id uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-OWNER)
    (asserts! (dispute-exists dispute-id) ERR-DISPUTE-NOT-FOUND)
    (asserts! (is-eq (get-dispute-status dispute-id) STATUS-OPEN) ERR-DISPUTE-CLOSED)
    (let
      (
        (d (unwrap-panic (map-get? disputes { dispute-id: dispute-id })))
      )
      (map-set disputes
        { dispute-id: dispute-id }
        (merge d { status: STATUS-CLOSED, resolved-at: stacks-block-height })
      )
      (ok true)
    )
  )
)

;; -------------------------------------------------------
;; Public Functions - Property Owners
;; -------------------------------------------------------

;; File a new valuation dispute
(define-public (file-dispute
    (property-id    (string-ascii 64))
    (assessed-value uint)
    (owner-estimate uint)
    (evidence-uri   (string-ascii 256)))
  (begin
    (asserts! (> (len property-id)    u0) ERR-INVALID-STRING)
    (asserts! (> assessed-value       u0) ERR-INVALID-VALUE)
    (asserts! (> owner-estimate       u0) ERR-INVALID-VALUE)
    (let
      (
        (dispute-id (var-get next-dispute-id))
      )
      (map-set disputes
        { dispute-id: dispute-id }
        {
          owner:           tx-sender,
          property-id:     property-id,
          assessed-value:  assessed-value,
          owner-estimate:  owner-estimate,
          evidence-uri:    evidence-uri,
          status:          STATUS-OPEN,
          appraisal-count: u0,
          final-value:     u0,
          created-at:      stacks-block-height,
          resolved-at:     u0
        }
      )
      (map-set dispute-value-sum { dispute-id: dispute-id } { total: u0 })
      (var-set next-dispute-id (+ dispute-id u1))
      (ok dispute-id)
    )
  )
)

;; Property owner can withdraw / close their own open dispute
(define-public (withdraw-dispute (dispute-id uint))
  (begin
    (asserts! (dispute-exists dispute-id) ERR-DISPUTE-NOT-FOUND)
    (let
      (
        (d (unwrap-panic (map-get? disputes { dispute-id: dispute-id })))
      )
      (asserts! (is-eq (get owner d) tx-sender) ERR-NOT-DISPUTE-OWNER)
      (asserts! (is-eq (get status d) STATUS-OPEN) ERR-DISPUTE-CLOSED)
      (map-set disputes
        { dispute-id: dispute-id }
        (merge d { status: STATUS-CLOSED, resolved-at: stacks-block-height })
      )
      (ok true)
    )
  )
)

;; -------------------------------------------------------
;; Public Functions - Validators
;; -------------------------------------------------------

;; Submit an appraisal for an open dispute
(define-public (submit-appraisal
    (dispute-id      uint)
    (appraised-value uint)
    (evidence-uri    (string-ascii 256)))
  (begin
    ;; Caller must be a registered, active validator
    (asserts! (validator-exists tx-sender)         ERR-NOT-VALIDATOR)
    (asserts! (get-validator-active tx-sender)     ERR-VALIDATOR-INACTIVE)
    ;; Dispute must exist and be open
    (asserts! (dispute-exists dispute-id)          ERR-DISPUTE-NOT-FOUND)
    (asserts! (is-eq (get-dispute-status dispute-id) STATUS-OPEN) ERR-DISPUTE-CLOSED)
    ;; One appraisal per validator per dispute
    (asserts! (is-none (map-get? appraisals { dispute-id: dispute-id, validator: tx-sender }))
              ERR-ALREADY-APPRAISED)
    (asserts! (> appraised-value u0) ERR-INVALID-VALUE)
    (let
      (
        (d           (unwrap-panic (map-get? disputes   { dispute-id: dispute-id })))
        (v           (unwrap-panic (map-get? validators { validator: tx-sender })))
        (new-count   (+ (get appraisal-count d) u1))
        (new-sum     (add-to-value-sum dispute-id appraised-value))
      )
      ;; Store the appraisal
      (map-set appraisals
        { dispute-id: dispute-id, validator: tx-sender }
        {
          appraised-value: appraised-value,
          evidence-uri:    evidence-uri,
          submitted-at:    stacks-block-height
        }
      )
      ;; Update validator appraisal count
      (map-set validators
        { validator: tx-sender }
        (merge v { appraisal-count: (+ (get appraisal-count v) u1) })
      )
      ;; Update dispute appraisal count
      (map-set disputes
        { dispute-id: dispute-id }
        (merge d { appraisal-count: new-count })
      )
      ;; If quorum reached, automatically resolve with averaged value
      (if (>= new-count QUORUM)
        (let
          (
            (avg-value (safe-div new-sum new-count))
          )
          (map-set disputes
            { dispute-id: dispute-id }
            (merge
              (unwrap-panic (map-get? disputes { dispute-id: dispute-id }))
              {
                status:      STATUS-RESOLVED,
                final-value: avg-value,
                resolved-at: stacks-block-height
              }
            )
          )
          (ok avg-value)
        )
        (ok u0)
      )
    )
  )
)

;; -------------------------------------------------------
;; Read-Only Functions
;; -------------------------------------------------------

;; Get validator info
(define-read-only (get-validator (who principal))
  (map-get? validators { validator: who })
)

;; Get dispute info
(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

;; Get an appraisal for a specific (dispute, validator) pair
(define-read-only (get-appraisal (dispute-id uint) (validator principal))
  (map-get? appraisals { dispute-id: dispute-id, validator: validator })
)

;; Get the running sum of appraised values for a dispute
(define-read-only (get-dispute-value-sum (dispute-id uint))
  (default-to { total: u0 }
    (map-get? dispute-value-sum { dispute-id: dispute-id }))
)

;; Get total number of active validators
(define-read-only (get-total-validators)
  (var-get total-validators)
)

;; Get the quorum threshold
(define-read-only (get-quorum)
  QUORUM
)

;; Get the next dispute ID (preview)
(define-read-only (get-next-dispute-id)
  (var-get next-dispute-id)
)

;; Check if a dispute is open
(define-read-only (is-dispute-open (dispute-id uint))
  (is-eq (get-dispute-status dispute-id) STATUS-OPEN)
)

;; Check if a dispute has been resolved
(define-read-only (is-dispute-resolved (dispute-id uint))
  (is-eq (get-dispute-status dispute-id) STATUS-RESOLVED)
)

;; Check if an address is an active validator
(define-read-only (is-active-validator (who principal))
  (get-validator-active who)
)
