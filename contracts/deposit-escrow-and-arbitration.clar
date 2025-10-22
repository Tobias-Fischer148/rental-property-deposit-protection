;; Deposit Escrow and Arbitration Contract
;; Manages security deposits with automated release triggers and dispute resolution
;; Handles multi-party signatures, assessor integration, and compliance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-already-exists (err u203))
(define-constant err-invalid-amount (err u204))
(define-constant err-insufficient-balance (err u205))
(define-constant err-invalid-status (err u206))
(define-constant err-already-signed (err u207))
(define-constant err-not-ready-for-release (err u208))
(define-constant err-transfer-failed (err u209))

;; Deposit Status Constants
(define-constant status-pending u1)
(define-constant status-active u2)
(define-constant status-under-review u3)
(define-constant status-disputed u4)
(define-constant status-released u5)
(define-constant status-partially-released u6)

;; Data Variables
(define-data-var escrow-id-nonce uint u0)
(define-data-var claim-id-nonce uint u0)
(define-data-var dispute-id-nonce uint u0)
(define-data-var interest-rate uint u200) ;; 2% represented as 200 basis points

;; Data Maps
(define-map escrow-accounts
  { escrow-id: uint }
  {
    property-id: uint,
    landlord: principal,
    tenant: principal,
    deposit-amount: uint,
    interest-accrued: uint,
    status: uint,
    created-at: uint,
    release-date: (optional uint),
    lease-end-date: uint,
    auto-release-enabled: bool
  }
)

(define-map damage-claims
  { claim-id: uint }
  {
    escrow-id: uint,
    claimed-by: principal,
    claim-amount: uint,
    description: (string-utf8 512),
    evidence-hash: (string-ascii 64),
    created-at: uint,
    landlord-signed: bool,
    tenant-signed: bool,
    assessor-signed: bool,
    approved: bool,
    rejected: bool
  }
)

(define-map disputes
  { dispute-id: uint }
  {
    claim-id: uint,
    escrow-id: uint,
    initiated-by: principal,
    reason: (string-utf8 1024),
    created-at: uint,
    assigned-assessor: (optional principal),
    assessor-decision: (optional (string-utf8 512)),
    awarded-amount: (optional uint),
    resolved: bool,
    resolution-date: (optional uint)
  }
)

(define-map certified-assessors
  { assessor: principal }
  {
    region: (string-ascii 32),
    specialization: (string-ascii 64),
    cases-resolved: uint,
    rating: uint,
    certified-at: uint,
    active: bool
  }
)

(define-map partial-releases
  { escrow-id: uint, release-number: uint }
  {
    amount: uint,
    recipient: principal,
    reason: (string-ascii 128),
    approved-by-landlord: bool,
    approved-by-tenant: bool,
    released-at: uint
  }
)

(define-map compliance-rules
  { jurisdiction: (string-ascii 32) }
  {
    max-deposit-months: uint,
    interest-required: bool,
    max-hold-days: uint,
    require-inspection: bool,
    last-updated: uint
  }
)

;; Read-only functions
(define-read-only (get-escrow-account (escrow-id uint))
  (map-get? escrow-accounts { escrow-id: escrow-id })
)

(define-read-only (get-damage-claim (claim-id uint))
  (map-get? damage-claims { claim-id: claim-id })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-assessor-info (assessor principal))
  (map-get? certified-assessors { assessor: assessor })
)

(define-read-only (get-partial-release (escrow-id uint) (release-number uint))
  (map-get? partial-releases { escrow-id: escrow-id, release-number: release-number })
)

(define-read-only (get-compliance-rules (jurisdiction (string-ascii 32)))
  (map-get? compliance-rules { jurisdiction: jurisdiction })
)

(define-read-only (calculate-interest (principal-amount uint) (blocks-elapsed uint))
  (let
    (
      (rate (var-get interest-rate))
      (interest (/ (* (* principal-amount rate) blocks-elapsed) u10000000))
    )
    interest
  )
)

(define-read-only (get-total-balance (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrow-accounts { escrow-id: escrow-id }) (err u0)))
      (deposit (get deposit-amount escrow))
      (interest (get interest-accrued escrow))
    )
    (ok (+ deposit interest))
  )
)

;; Public functions
(define-public (create-escrow
  (property-id uint)
  (landlord principal)
  (tenant principal)
  (deposit-amount uint)
  (lease-end-date uint)
  (auto-release bool))
  (let
    (
      (new-escrow-id (+ (var-get escrow-id-nonce) u1))
    )
    (asserts! (> deposit-amount u0) err-invalid-amount)
    (asserts! (> lease-end-date burn-block-height) err-invalid-amount)
    (try! (stx-transfer? deposit-amount tx-sender (as-contract tx-sender)))
    (map-set escrow-accounts
      { escrow-id: new-escrow-id }
      {
        property-id: property-id,
        landlord: landlord,
        tenant: tenant,
        deposit-amount: deposit-amount,
        interest-accrued: u0,
        status: status-active,
        created-at: burn-block-height,
        release-date: none,
        lease-end-date: lease-end-date,
        auto-release-enabled: auto-release
      }
    )
    (var-set escrow-id-nonce new-escrow-id)
    (ok new-escrow-id)
  )
)

(define-public (file-damage-claim
  (escrow-id uint)
  (claim-amount uint)
  (description (string-utf8 512))
  (evidence-hash (string-ascii 64)))
  (let
    (
      (escrow (unwrap! (map-get? escrow-accounts { escrow-id: escrow-id }) err-not-found))
      (new-claim-id (+ (var-get claim-id-nonce) u1))
    )
    (asserts! (is-eq tx-sender (get landlord escrow)) err-unauthorized)
    (asserts! (> claim-amount u0) err-invalid-amount)
    (asserts! (<= claim-amount (get deposit-amount escrow)) err-invalid-amount)
    (map-set damage-claims
      { claim-id: new-claim-id }
      {
        escrow-id: escrow-id,
        claimed-by: tx-sender,
        claim-amount: claim-amount,
        description: description,
        evidence-hash: evidence-hash,
        created-at: burn-block-height,
        landlord-signed: true,
        tenant-signed: false,
        assessor-signed: false,
        approved: false,
        rejected: false
      }
    )
    (map-set escrow-accounts
      { escrow-id: escrow-id }
      (merge escrow { status: status-under-review })
    )
    (var-set claim-id-nonce new-claim-id)
    (ok new-claim-id)
  )
)

(define-public (sign-damage-claim (claim-id uint) (approve bool))
  (let
    (
      (claim (unwrap! (map-get? damage-claims { claim-id: claim-id }) err-not-found))
      (escrow (unwrap! (map-get? escrow-accounts { escrow-id: (get escrow-id claim) }) err-not-found))
    )
    (asserts! (or
      (is-eq tx-sender (get tenant escrow))
      (is-some (map-get? certified-assessors { assessor: tx-sender }))
    ) err-unauthorized)
    
    (if (is-eq tx-sender (get tenant escrow))
      (begin
        (asserts! (not (get tenant-signed claim)) err-already-signed)
        (map-set damage-claims
          { claim-id: claim-id }
          (merge claim {
            tenant-signed: true,
            approved: approve,
            rejected: (not approve)
          })
        )
        (ok true)
      )
      (begin
        (asserts! (not (get assessor-signed claim)) err-already-signed)
        (map-set damage-claims
          { claim-id: claim-id }
          (merge claim {
            assessor-signed: true,
            approved: approve,
            rejected: (not approve)
          })
        )
        (ok true)
      )
    )
  )
)

(define-public (initiate-dispute
  (claim-id uint)
  (reason (string-utf8 1024)))
  (let
    (
      (claim (unwrap! (map-get? damage-claims { claim-id: claim-id }) err-not-found))
      (escrow (unwrap! (map-get? escrow-accounts { escrow-id: (get escrow-id claim) }) err-not-found))
      (new-dispute-id (+ (var-get dispute-id-nonce) u1))
    )
    (asserts! (or
      (is-eq tx-sender (get landlord escrow))
      (is-eq tx-sender (get tenant escrow))
    ) err-unauthorized)
    (map-set disputes
      { dispute-id: new-dispute-id }
      {
        claim-id: claim-id,
        escrow-id: (get escrow-id claim),
        initiated-by: tx-sender,
        reason: reason,
        created-at: burn-block-height,
        assigned-assessor: none,
        assessor-decision: none,
        awarded-amount: none,
        resolved: false,
        resolution-date: none
      }
    )
    (map-set escrow-accounts
      { escrow-id: (get escrow-id claim) }
      (merge escrow { status: status-disputed })
    )
    (var-set dispute-id-nonce new-dispute-id)
    (ok new-dispute-id)
  )
)

(define-public (assign-assessor-to-dispute (dispute-id uint) (assessor principal))
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-not-found))
      (assessor-info (unwrap! (map-get? certified-assessors { assessor: assessor }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get active assessor-info) err-unauthorized)
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute { assigned-assessor: (some assessor) })
    )
    (ok true)
  )
)

(define-public (resolve-dispute
  (dispute-id uint)
  (decision (string-utf8 512))
  (awarded-amount uint))
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-not-found))
      (escrow (unwrap! (map-get? escrow-accounts { escrow-id: (get escrow-id dispute) }) err-not-found))
    )
    (asserts! (is-eq (some tx-sender) (get assigned-assessor dispute)) err-unauthorized)
    (asserts! (<= awarded-amount (get deposit-amount escrow)) err-invalid-amount)
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        assessor-decision: (some decision),
        awarded-amount: (some awarded-amount),
        resolved: true,
        resolution-date: (some burn-block-height)
      })
    )
    (let
      (
        (assessor-info (unwrap! (map-get? certified-assessors { assessor: tx-sender }) err-not-found))
      )
      (map-set certified-assessors
        { assessor: tx-sender }
        (merge assessor-info { cases-resolved: (+ (get cases-resolved assessor-info) u1) })
      )
    )
    (ok true)
  )
)

(define-public (release-deposit (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrow-accounts { escrow-id: escrow-id }) err-not-found))
      (blocks-held (- burn-block-height (get created-at escrow)))
      (interest (calculate-interest (get deposit-amount escrow) blocks-held))
      (total-amount (+ (get deposit-amount escrow) interest))
    )
    (asserts! (or
      (is-eq tx-sender (get landlord escrow))
      (is-eq tx-sender (get tenant escrow))
    ) err-unauthorized)
    (asserts! (or
      (>= burn-block-height (get lease-end-date escrow))
      (get auto-release-enabled escrow)
    ) err-not-ready-for-release)
    (asserts! (is-eq (get status escrow) status-active) err-invalid-status)
    (try! (as-contract (stx-transfer? total-amount tx-sender (get tenant escrow))))
    (map-set escrow-accounts
      { escrow-id: escrow-id }
      (merge escrow {
        status: status-released,
        release-date: (some burn-block-height),
        interest-accrued: interest
      })
    )
    (ok total-amount)
  )
)

(define-public (partial-release
  (escrow-id uint)
  (release-number uint)
  (amount uint)
  (recipient principal)
  (reason (string-ascii 128)))
  (let
    (
      (escrow (unwrap! (map-get? escrow-accounts { escrow-id: escrow-id }) err-not-found))
    )
    (asserts! (or
      (is-eq tx-sender (get landlord escrow))
      (is-eq tx-sender (get tenant escrow))
    ) err-unauthorized)
    (asserts! (<= amount (get deposit-amount escrow)) err-invalid-amount)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (map-set partial-releases
      { escrow-id: escrow-id, release-number: release-number }
      {
        amount: amount,
        recipient: recipient,
        reason: reason,
        approved-by-landlord: (is-eq tx-sender (get landlord escrow)),
        approved-by-tenant: (is-eq tx-sender (get tenant escrow)),
        released-at: burn-block-height
      }
    )
    (map-set escrow-accounts
      { escrow-id: escrow-id }
      (merge escrow {
        deposit-amount: (- (get deposit-amount escrow) amount),
        status: status-partially-released
      })
    )
    (ok true)
  )
)

(define-public (certify-assessor
  (assessor principal)
  (region (string-ascii 32))
  (specialization (string-ascii 64)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set certified-assessors
      { assessor: assessor }
      {
        region: region,
        specialization: specialization,
        cases-resolved: u0,
        rating: u5,
        certified-at: burn-block-height,
        active: true
      }
    )
    (ok true)
  )
)

(define-public (update-compliance-rules
  (jurisdiction (string-ascii 32))
  (max-deposit-months uint)
  (interest-required bool)
  (max-hold-days uint)
  (require-inspection bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set compliance-rules
      { jurisdiction: jurisdiction }
      {
        max-deposit-months: max-deposit-months,
        interest-required: interest-required,
        max-hold-days: max-hold-days,
        require-inspection: require-inspection,
        last-updated: burn-block-height
      }
    )
    (ok true)
  )
)

(define-public (update-interest-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rate u1000) err-invalid-amount) ;; Max 10%
    (var-set interest-rate new-rate)
    (ok true)
  )
)

;; title: deposit-escrow-and-arbitration
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

