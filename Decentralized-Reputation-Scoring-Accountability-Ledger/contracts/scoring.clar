;; Decentralized Reputation Scoring & Accountability Ledger
(define-constant tribunal-chair tx-sender)

;; KarmaChain exception codes
(define-constant err-standing-insufficient (err u1400))
(define-constant err-record-already-filed (err u1401))
(define-constant err-record-not-found (err u1402))
(define-constant err-deliberation-concluded (err u1403))
(define-constant err-deliberation-ongoing (err u1404))
(define-constant err-testimony-weight-low (err u1405))
(define-constant err-not-witness (err u1406))
(define-constant err-not-subject (err u1407))
(define-constant err-witness-already-testified (err u1408))
(define-constant err-testimony-window-lapsed (err u1409))
(define-constant err-baseline-score-unmet (err u1410))
(define-constant err-tribunal-exclusive (err u1411))
(define-constant err-testimony-suspended (err u1412))
(define-constant err-blank-subject-handle (err u1413))
(define-constant err-blank-context-hash (err u1414))
(define-constant err-blank-evidence-ref (err u1415))

;; Reputation ledger
(define-map reputation-records
  { record-number: uint }
  {
    subject: principal,
    subject-handle: (string-ascii 64),
    context-hash: (string-ascii 256),
    evidence-ref: (string-ascii 256),
    opened-at-block: uint,
    testimony-deadline: uint,
    baseline-score: uint,
    apex-testimony: uint,
    primary-witness: (optional principal),
    accepting-testimony: bool,
    concluded: bool
  }
)

(define-map witness-testimonies
  { record-number: uint, witness: principal }
  { testimony-weight: uint, testified-at-block: uint }
)

;; Record numbering
(define-data-var record-numbering uint u1)

;; Tribunal processing levy (1% = 100 basis points)
(define-data-var tribunal-levy-bps uint u100)

;; Ledger queries

(define-read-only (get-reputation-record (record-number uint))
  (map-get? reputation-records { record-number: record-number })
)

(define-read-only (get-witness-testimony (record-number uint) (witness principal))
  (map-get? witness-testimonies { record-number: record-number, witness: witness })
)

(define-read-only (record-filed (record-number uint))
  (is-some (get-reputation-record record-number))
)

(define-read-only (is-accepting-testimony (record-number uint))
  (match (get-reputation-record record-number)
    rec-info (and
               (get accepting-testimony rec-info)
               (< block-height (get testimony-deadline rec-info))
             )
    false
  )
)

(define-read-only (is-deliberation-concluded (record-number uint))
  (match (get-reputation-record record-number)
    rec-info (>= block-height (get testimony-deadline rec-info))
    false
  )
)

(define-read-only (get-next-record-number)
  (var-get record-numbering)
)

(define-read-only (get-tribunal-levy-bps)
  (var-get tribunal-levy-bps)
)

(define-read-only (compute-tribunal-levy (amount uint))
  (/ (* amount (var-get tribunal-levy-bps)) u10000)
)

;; Private computations

(define-private (compute-subject-net (amount uint))
  (- amount (compute-tribunal-levy amount))
)

(define-private (valid-subject-handle (handle (string-ascii 64)))
  (> (len handle) u0)
)

(define-private (valid-context-hash (ctx (string-ascii 256)))
  (> (len ctx) u0)
)

(define-private (valid-evidence-ref (evidence (string-ascii 256)))
  (> (len evidence) u0)
)

;; Core reputation operations

(define-public (open-reputation-record
                (subject-handle (string-ascii 64))
                (context-hash (string-ascii 256))
                (evidence-ref (string-ascii 256))
                (testimony-period uint)
                (baseline-score uint))
  (let ((record-number (var-get record-numbering))
        (opened-at-block block-height)
        (testimony-deadline (+ block-height testimony-period)))
    (begin
      (asserts! (valid-subject-handle subject-handle) err-blank-subject-handle)
      (asserts! (valid-context-hash context-hash) err-blank-context-hash)
      (asserts! (valid-evidence-ref evidence-ref) err-blank-evidence-ref)
      (asserts! (> testimony-period u0) err-testimony-window-lapsed)
      (asserts! (> baseline-score u0) err-baseline-score-unmet)

      (map-set reputation-records
        { record-number: record-number }
        {
          subject: tx-sender,
          subject-handle: subject-handle,
          context-hash: context-hash,
          evidence-ref: evidence-ref,
          opened-at-block: opened-at-block,
          testimony-deadline: testimony-deadline,
          baseline-score: baseline-score,
          apex-testimony: u0,
          primary-witness: none,
          accepting-testimony: true,
          concluded: false
        }
      )

      (var-set record-numbering (+ record-number u1))

      (ok record-number)
    )
  )
)

(define-public (submit-testimony (record-number uint) (testimony-weight uint))
  (let ((rec-info (unwrap! (get-reputation-record record-number) err-record-not-found)))
    (begin
      (asserts! (get accepting-testimony rec-info) err-testimony-suspended)
      (asserts! (< block-height (get testimony-deadline rec-info)) err-deliberation-concluded)

      (asserts! (if (is-some (get primary-witness rec-info))
                   (> testimony-weight (get apex-testimony rec-info))
                   (>= testimony-weight (get baseline-score rec-info)))
               err-testimony-weight-low)

      (map-set witness-testimonies
        { record-number: record-number, witness: tx-sender }
        { testimony-weight: testimony-weight, testified-at-block: block-height }
      )

      (map-set reputation-records
        { record-number: record-number }
        (merge rec-info {
          apex-testimony: testimony-weight,
          primary-witness: (some tx-sender)
        })
      )

      (ok true)
    )
  )
)

(define-public (conclude-deliberation (record-number uint))
  (let ((rec-info (unwrap! (get-reputation-record record-number) err-record-not-found)))
    (begin
      (asserts! (is-eq tx-sender (get subject rec-info)) err-not-subject)
      (asserts! (get accepting-testimony rec-info) err-testimony-suspended)
      (asserts! (< block-height (get testimony-deadline rec-info)) err-deliberation-concluded)

      (map-set reputation-records
        { record-number: record-number }
        (merge rec-info {
          accepting-testimony: false,
          testimony-deadline: block-height
        })
      )

      (ok true)
    )
  )
)

(define-public (withdraw-record (record-number uint))
  (let ((rec-info (unwrap! (get-reputation-record record-number) err-record-not-found)))
    (begin
      (asserts! (is-eq tx-sender (get subject rec-info)) err-not-subject)
      (asserts! (get accepting-testimony rec-info) err-testimony-suspended)
      (asserts! (is-eq (get apex-testimony rec-info) u0) err-testimony-weight-low)

      (map-set reputation-records
        { record-number: record-number }
        (merge rec-info { accepting-testimony: false })
      )

      (ok true)
    )
  )
)

;; Tribunal administration

(define-public (set-tribunal-levy (updated-levy-bps uint))
  (begin
    (asserts! (is-eq tx-sender tribunal-chair) err-tribunal-exclusive)
    (asserts! (<= updated-levy-bps u1000) err-standing-insufficient)
    (ok (var-set tribunal-levy-bps updated-levy-bps))
  )
)
