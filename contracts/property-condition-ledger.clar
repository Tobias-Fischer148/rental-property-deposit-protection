;; Property Condition Ledger Contract
;; Stores timestamped, hash-verified documentation of property conditions
;; Manages inspection reports, maintenance histories, and damage assessments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-data (err u104))
(define-constant err-invalid-status (err u105))

;; Data Variables
(define-data-var property-id-nonce uint u0)
(define-data-var inspection-id-nonce uint u0)
(define-data-var damage-assessment-nonce uint u0)

;; Property Status Types
(define-constant status-active u1)
(define-constant status-move-in-documented u2)
(define-constant status-move-out-documented u3)
(define-constant status-closed u4)

;; Data Maps
(define-map properties
  { property-id: uint }
  {
    landlord: principal,
    tenant: (optional principal),
    address: (string-ascii 256),
    created-at: uint,
    status: uint,
    lease-start: (optional uint),
    lease-end: (optional uint)
  }
)

(define-map property-conditions
  { property-id: uint, condition-type: (string-ascii 32) }
  {
    photo-hash: (string-ascii 64),
    video-hash: (optional (string-ascii 64)),
    description: (string-utf8 512),
    recorded-by: principal,
    timestamp: uint,
    room: (string-ascii 64)
  }
)

(define-map inspection-reports
  { inspection-id: uint }
  {
    property-id: uint,
    inspector: principal,
    report-hash: (string-ascii 64),
    inspection-date: uint,
    findings: (string-utf8 1024),
    overall-condition: (string-ascii 32),
    certified: bool
  }
)

(define-map maintenance-records
  { property-id: uint, request-id: uint }
  {
    description: (string-utf8 512),
    requested-by: principal,
    requested-at: uint,
    completed-at: (optional uint),
    cost: uint,
    documentation-hash: (optional (string-ascii 64)),
    approved-by: (optional principal)
  }
)

(define-map damage-assessments
  { assessment-id: uint }
  {
    property-id: uint,
    damage-type: (string-ascii 64),
    severity: (string-ascii 16),
    location: (string-ascii 64),
    estimated-cost: uint,
    market-rate: uint,
    assessed-by: principal,
    assessed-at: uint,
    photo-hash: (string-ascii 64),
    description: (string-utf8 512)
  }
)

(define-map repair-cost-database
  { damage-category: (string-ascii 64), region: (string-ascii 32) }
  {
    low-estimate: uint,
    mid-estimate: uint,
    high-estimate: uint,
    last-updated: uint
  }
)

(define-map authorized-inspectors
  { inspector: principal }
  { certified: bool, specialization: (string-ascii 64), added-at: uint }
)

;; Read-only functions
(define-read-only (get-property (property-id uint))
  (map-get? properties { property-id: property-id })
)

(define-read-only (get-property-condition (property-id uint) (condition-type (string-ascii 32)))
  (map-get? property-conditions { property-id: property-id, condition-type: condition-type })
)

(define-read-only (get-inspection-report (inspection-id uint))
  (map-get? inspection-reports { inspection-id: inspection-id })
)

(define-read-only (get-maintenance-record (property-id uint) (request-id uint))
  (map-get? maintenance-records { property-id: property-id, request-id: request-id })
)

(define-read-only (get-damage-assessment (assessment-id uint))
  (map-get? damage-assessments { assessment-id: assessment-id })
)

(define-read-only (get-repair-cost (damage-category (string-ascii 64)) (region (string-ascii 32)))
  (map-get? repair-cost-database { damage-category: damage-category, region: region })
)

(define-read-only (is-authorized-inspector (inspector principal))
  (is-some (map-get? authorized-inspectors { inspector: inspector }))
)

(define-read-only (get-property-id-nonce)
  (var-get property-id-nonce)
)

;; Public functions
(define-public (register-property (address (string-ascii 256)))
  (let
    (
      (new-property-id (+ (var-get property-id-nonce) u1))
    )
    (asserts! (> (len address) u0) err-invalid-data)
    (map-set properties
      { property-id: new-property-id }
      {
        landlord: tx-sender,
        tenant: none,
        address: address,
        created-at: burn-block-height,
        status: status-active,
        lease-start: none,
        lease-end: none
      }
    )
    (var-set property-id-nonce new-property-id)
    (ok new-property-id)
  )
)

(define-public (assign-tenant (property-id uint) (tenant principal) (lease-start uint) (lease-end uint))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get landlord property)) err-unauthorized)
    (asserts! (< lease-start lease-end) err-invalid-data)
    (map-set properties
      { property-id: property-id }
      (merge property {
        tenant: (some tenant),
        lease-start: (some lease-start),
        lease-end: (some lease-end),
        status: status-active
      })
    )
    (ok true)
  )
)

(define-public (record-condition 
  (property-id uint)
  (condition-type (string-ascii 32))
  (photo-hash (string-ascii 64))
  (video-hash (optional (string-ascii 64)))
  (description (string-utf8 512))
  (room (string-ascii 64)))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-not-found))
    )
    (asserts! (or 
      (is-eq tx-sender (get landlord property))
      (is-eq (some tx-sender) (get tenant property))
    ) err-unauthorized)
    (asserts! (> (len photo-hash) u0) err-invalid-data)
    (map-set property-conditions
      { property-id: property-id, condition-type: condition-type }
      {
        photo-hash: photo-hash,
        video-hash: video-hash,
        description: description,
        recorded-by: tx-sender,
        timestamp: burn-block-height,
        room: room
      }
    )
    (ok true)
  )
)

(define-public (submit-inspection-report
  (property-id uint)
  (report-hash (string-ascii 64))
  (findings (string-utf8 1024))
  (overall-condition (string-ascii 32)))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-not-found))
      (new-inspection-id (+ (var-get inspection-id-nonce) u1))
      (is-certified (is-authorized-inspector tx-sender))
    )
    (asserts! (> (len report-hash) u0) err-invalid-data)
    (map-set inspection-reports
      { inspection-id: new-inspection-id }
      {
        property-id: property-id,
        inspector: tx-sender,
        report-hash: report-hash,
        inspection-date: burn-block-height,
        findings: findings,
        overall-condition: overall-condition,
        certified: is-certified
      }
    )
    (var-set inspection-id-nonce new-inspection-id)
    (ok new-inspection-id)
  )
)

(define-public (record-maintenance
  (property-id uint)
  (request-id uint)
  (description (string-utf8 512))
  (cost uint)
  (documentation-hash (optional (string-ascii 64))))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get landlord property)) err-unauthorized)
    (map-set maintenance-records
      { property-id: property-id, request-id: request-id }
      {
        description: description,
        requested-by: tx-sender,
        requested-at: burn-block-height,
        completed-at: (some burn-block-height),
        cost: cost,
        documentation-hash: documentation-hash,
        approved-by: (some tx-sender)
      }
    )
    (ok true)
  )
)

(define-public (create-damage-assessment
  (property-id uint)
  (damage-type (string-ascii 64))
  (severity (string-ascii 16))
  (location (string-ascii 64))
  (estimated-cost uint)
  (market-rate uint)
  (photo-hash (string-ascii 64))
  (description (string-utf8 512)))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-not-found))
      (new-assessment-id (+ (var-get damage-assessment-nonce) u1))
    )
    (asserts! (or
      (is-eq tx-sender (get landlord property))
      (is-authorized-inspector tx-sender)
    ) err-unauthorized)
    (asserts! (> (len photo-hash) u0) err-invalid-data)
    (map-set damage-assessments
      { assessment-id: new-assessment-id }
      {
        property-id: property-id,
        damage-type: damage-type,
        severity: severity,
        location: location,
        estimated-cost: estimated-cost,
        market-rate: market-rate,
        assessed-by: tx-sender,
        assessed-at: burn-block-height,
        photo-hash: photo-hash,
        description: description
      }
    )
    (var-set damage-assessment-nonce new-assessment-id)
    (ok new-assessment-id)
  )
)

(define-public (update-repair-costs
  (damage-category (string-ascii 64))
  (region (string-ascii 32))
  (low-estimate uint)
  (mid-estimate uint)
  (high-estimate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= low-estimate mid-estimate) err-invalid-data)
    (asserts! (<= mid-estimate high-estimate) err-invalid-data)
    (map-set repair-cost-database
      { damage-category: damage-category, region: region }
      {
        low-estimate: low-estimate,
        mid-estimate: mid-estimate,
        high-estimate: high-estimate,
        last-updated: burn-block-height
      }
    )
    (ok true)
  )
)

(define-public (authorize-inspector (inspector principal) (specialization (string-ascii 64)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-inspectors
      { inspector: inspector }
      {
        certified: true,
        specialization: specialization,
        added-at: burn-block-height
      }
    )
    (ok true)
  )
)

(define-public (update-property-status (property-id uint) (new-status uint))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get landlord property)) err-unauthorized)
    (asserts! (<= new-status status-closed) err-invalid-status)
    (map-set properties
      { property-id: property-id }
      (merge property { status: new-status })
    )
    (ok true)
  )
)

;; title: property-condition-ledger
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

