
;; title: quality-inspector
;; version: 1.0.0
;; summary: Manufacturing inspection system with defect tracking and supplier monitoring
;; description: Smart contract for quality control documentation, defect tracking, corrective actions, and supplier performance monitoring

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-unauthorized (err u104))

;; data vars
(define-data-var inspection-id-nonce uint u0)
(define-data-var defect-id-nonce uint u0)
(define-data-var supplier-id-nonce uint u0)
(define-data-var corrective-action-id-nonce uint u0)

;; data maps
(define-map inspections
  { inspection-id: uint }
  {
    product-id: (string-ascii 64),
    inspector: principal,
    timestamp: uint,
    status: (string-ascii 20), ;; "pending", "passed", "failed", "reviewed"
    batch-number: (string-ascii 32),
    supplier-id: uint,
    notes: (string-utf8 500)
  }
)

(define-map defects
  { defect-id: uint }
  {
    inspection-id: uint,
    defect-type: (string-ascii 64),
    severity: (string-ascii 10), ;; "low", "medium", "high", "critical"
    description: (string-utf8 500),
    detected-by: principal,
    timestamp: uint,
    corrective-action-id: (optional uint)
  }
)

(define-map suppliers
  { supplier-id: uint }
  {
    name: (string-ascii 128),
    contact-info: (string-utf8 200),
    performance-score: uint, ;; 0-100
    total-inspections: uint,
    passed-inspections: uint,
    registered-by: principal,
    registration-date: uint,
    status: (string-ascii 20) ;; "active", "suspended", "blacklisted"
  }
)

(define-map corrective-actions
  { action-id: uint }
  {
    defect-id: uint,
    description: (string-utf8 500),
    assigned-to: principal,
    due-date: uint,
    status: (string-ascii 20), ;; "assigned", "in-progress", "completed", "overdue"
    created-by: principal,
    created-at: uint,
    completed-at: (optional uint)
  }
)

(define-map authorized-inspectors principal bool)

;; public functions

;; Add an authorized inspector (owner only)
(define-public (add-inspector (inspector principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-inspectors inspector true))
  )
)

;; Remove an authorized inspector (owner only)
(define-public (remove-inspector (inspector principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-inspectors inspector))
  )
)

;; Register a new supplier
(define-public (register-supplier (name (string-ascii 128)) (contact-info (string-utf8 200)))
  (let
    (
      (supplier-id (+ (var-get supplier-id-nonce) u1))
    )
    (asserts! (default-to false (map-get? authorized-inspectors tx-sender)) err-unauthorized)
    (var-set supplier-id-nonce supplier-id)
    (ok (map-set suppliers
      { supplier-id: supplier-id }
      {
        name: name,
        contact-info: contact-info,
        performance-score: u100,
        total-inspections: u0,
        passed-inspections: u0,
        registered-by: tx-sender,
        registration-date: stacks-block-height,
        status: "active"
      }
    ))
  )
)

;; Create a new inspection
(define-public (create-inspection 
    (product-id (string-ascii 64)) 
    (batch-number (string-ascii 32)) 
    (supplier-id uint) 
    (notes (string-utf8 500))
  )
  (let
    (
      (inspection-id (+ (var-get inspection-id-nonce) u1))
    )
    (asserts! (default-to false (map-get? authorized-inspectors tx-sender)) err-unauthorized)
    (asserts! (is-some (map-get? suppliers { supplier-id: supplier-id })) err-not-found)
    (var-set inspection-id-nonce inspection-id)
    (ok (map-set inspections
      { inspection-id: inspection-id }
      {
        product-id: product-id,
        inspector: tx-sender,
        timestamp: stacks-block-height,
        status: "pending",
        batch-number: batch-number,
        supplier-id: supplier-id,
        notes: notes
      }
    ))
  )
)

;; Update inspection status
(define-public (update-inspection-status (inspection-id uint) (status (string-ascii 20)))
  (let
    (
      (inspection (unwrap! (map-get? inspections { inspection-id: inspection-id }) err-not-found))
    )
    (asserts! (default-to false (map-get? authorized-inspectors tx-sender)) err-unauthorized)
    (asserts! (or (is-eq status "pending") (is-eq status "passed") (is-eq status "failed") (is-eq status "reviewed")) err-invalid-status)
    (ok (map-set inspections
      { inspection-id: inspection-id }
      (merge inspection { status: status })
    ))
  )
)

;; Record a defect
(define-public (record-defect 
    (inspection-id uint) 
    (defect-type (string-ascii 64)) 
    (severity (string-ascii 10)) 
    (description (string-utf8 500))
  )
  (let
    (
      (defect-id (+ (var-get defect-id-nonce) u1))
    )
    (asserts! (default-to false (map-get? authorized-inspectors tx-sender)) err-unauthorized)
    (asserts! (is-some (map-get? inspections { inspection-id: inspection-id })) err-not-found)
    (asserts! (or (is-eq severity "low") (is-eq severity "medium") (is-eq severity "high") (is-eq severity "critical")) err-invalid-status)
    (var-set defect-id-nonce defect-id)
    (ok (map-set defects
      { defect-id: defect-id }
      {
        inspection-id: inspection-id,
        defect-type: defect-type,
        severity: severity,
        description: description,
        detected-by: tx-sender,
        timestamp: stacks-block-height,
        corrective-action-id: none
      }
    ))
  )
)

;; Create corrective action
(define-public (create-corrective-action 
    (defect-id uint) 
    (description (string-utf8 500)) 
    (assigned-to principal) 
    (due-date uint)
  )
  (let
    (
      (action-id (+ (var-get corrective-action-id-nonce) u1))
      (defect (unwrap! (map-get? defects { defect-id: defect-id }) err-not-found))
    )
    (asserts! (default-to false (map-get? authorized-inspectors tx-sender)) err-unauthorized)
    (var-set corrective-action-id-nonce action-id)
    (map-set corrective-actions
      { action-id: action-id }
      {
        defect-id: defect-id,
        description: description,
        assigned-to: assigned-to,
        due-date: due-date,
        status: "assigned",
        created-by: tx-sender,
        created-at: stacks-block-height,
        completed-at: none
      }
    )
    ;; Link corrective action to defect
    (map-set defects
      { defect-id: defect-id }
      (merge defect { corrective-action-id: (some action-id) })
    )
    (ok action-id)
  )
)

;; Update corrective action status
(define-public (update-corrective-action-status (action-id uint) (status (string-ascii 20)))
  (let
    (
      (action (unwrap! (map-get? corrective-actions { action-id: action-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get assigned-to action)) (default-to false (map-get? authorized-inspectors tx-sender))) err-unauthorized)
    (asserts! (or (is-eq status "assigned") (is-eq status "in-progress") (is-eq status "completed") (is-eq status "overdue")) err-invalid-status)
    (ok (map-set corrective-actions
      { action-id: action-id }
      (merge action { 
        status: status,
        completed-at: (if (is-eq status "completed") (some stacks-block-height) (get completed-at action))
      })
    ))
  )
)

;; Update supplier performance after inspection
(define-public (update-supplier-performance (supplier-id uint) (passed bool))
  (let
    (
      (supplier (unwrap! (map-get? suppliers { supplier-id: supplier-id }) err-not-found))
      (new-total (+ (get total-inspections supplier) u1))
      (new-passed (if passed (+ (get passed-inspections supplier) u1) (get passed-inspections supplier)))
      (new-score (if (> new-total u0) (/ (* new-passed u100) new-total) u100))
    )
    (asserts! (default-to false (map-get? authorized-inspectors tx-sender)) err-unauthorized)
    (ok (map-set suppliers
      { supplier-id: supplier-id }
      (merge supplier {
        total-inspections: new-total,
        passed-inspections: new-passed,
        performance-score: new-score
      })
    ))
  )
)

;; read only functions

;; Get inspection details
(define-read-only (get-inspection (inspection-id uint))
  (map-get? inspections { inspection-id: inspection-id })
)

;; Get defect details
(define-read-only (get-defect (defect-id uint))
  (map-get? defects { defect-id: defect-id })
)

;; Get supplier details
(define-read-only (get-supplier (supplier-id uint))
  (map-get? suppliers { supplier-id: supplier-id })
)

;; Get corrective action details
(define-read-only (get-corrective-action (action-id uint))
  (map-get? corrective-actions { action-id: action-id })
)

;; Check if user is authorized inspector
(define-read-only (is-authorized-inspector (inspector principal))
  (default-to false (map-get? authorized-inspectors inspector))
)

;; Get current nonce values
(define-read-only (get-nonces)
  {
    inspection-id: (var-get inspection-id-nonce),
    defect-id: (var-get defect-id-nonce),
    supplier-id: (var-get supplier-id-nonce),
    corrective-action-id: (var-get corrective-action-id-nonce)
  }
)

