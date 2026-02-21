;; title: deployment-yaml-to-actual-code-ratio
;; version: 1.0.0
;; summary: Measures when your k8s configs exceed application logic
;; description: Tracks the ratio between deployment configuration complexity 
;;              and actual business logic - a satirical metric for over-engineering

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-DEPLOYMENT-NOT-FOUND (err u101))
(define-constant ERR-INVALID-RATIO (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-INPUT (err u104))

;; Thresholds for different alert levels
(define-constant THRESHOLD-WARNING u10)  ;; 10:1 ratio
(define-constant THRESHOLD-DANGER u50)   ;; 50:1 ratio
(define-constant THRESHOLD-CRITICAL u100) ;; 100:1 ratio

;; data vars
(define-data-var total-deployments uint u0)
(define-data-var total-yaml-lines uint u0)
(define-data-var total-code-lines uint u0)

;; data maps
;; Stores deployment information by service name
(define-map deployments
  { service-name: (string-ascii 64) }
  {
    yaml-lines: uint,
    code-lines: uint,
    ratio: uint,
    owner: principal,
    block-height: uint,
    last-updated: uint
  }
)

;; Tracks historical ratios for trend analysis
(define-map deployment-history
  { service-name: (string-ascii 64), version: uint }
  {
    yaml-lines: uint,
    code-lines: uint,
    ratio: uint,
    timestamp: uint
  }
)

;; Stores alert status for deployments
(define-map alert-status
  { service-name: (string-ascii 64) }
  {
    alert-level: (string-ascii 20),
    triggered: bool,
    message: (string-ascii 256)
  }
)

;; Version tracking for each deployment
(define-map deployment-versions
  { service-name: (string-ascii 64) }
  { current-version: uint }
)

;; public functions

;; Register a new deployment with yaml and code line counts
(define-public (register-deployment (service-name (string-ascii 64)) 
                                   (yaml-lines uint) 
                                   (code-lines uint))
  (let
    (
      (ratio (calculate-ratio yaml-lines code-lines))
      (current-block stacks-block-height)
    )
    ;; Validate inputs
    (asserts! (> yaml-lines u0) ERR-INVALID-INPUT)
    (asserts! (> code-lines u0) ERR-INVALID-INPUT)
    (asserts! (is-none (map-get? deployments { service-name: service-name })) ERR-ALREADY-EXISTS)
    
    ;; Store deployment data
    (map-set deployments
      { service-name: service-name }
      {
        yaml-lines: yaml-lines,
        code-lines: code-lines,
        ratio: ratio,
        owner: tx-sender,
        block-height: current-block,
        last-updated: current-block
      }
    )
    
    ;; Initialize version tracking
    (map-set deployment-versions
      { service-name: service-name }
      { current-version: u1 }
    )
    
    ;; Store in history
    (map-set deployment-history
      { service-name: service-name, version: u1 }
      {
        yaml-lines: yaml-lines,
        code-lines: code-lines,
        ratio: ratio,
        timestamp: current-block
      }
    )
    
    ;; Update global stats
    (var-set total-deployments (+ (var-get total-deployments) u1))
    (var-set total-yaml-lines (+ (var-get total-yaml-lines) yaml-lines))
    (var-set total-code-lines (+ (var-get total-code-lines) code-lines))
    
    ;; Check and set alerts
    (unwrap-panic (check-and-set-alert service-name ratio))
    
    (ok ratio)
  )
)

;; Update an existing deployment
(define-public (update-deployment (service-name (string-ascii 64)) 
                                 (yaml-lines uint) 
                                 (code-lines uint))
  (let
    (
      (deployment (unwrap! (map-get? deployments { service-name: service-name }) ERR-DEPLOYMENT-NOT-FOUND))
      (ratio (calculate-ratio yaml-lines code-lines))
      (version-data (unwrap! (map-get? deployment-versions { service-name: service-name }) ERR-DEPLOYMENT-NOT-FOUND))
      (new-version (+ (get current-version version-data) u1))
      (current-block stacks-block-height)
    )
    ;; Validate ownership
    (asserts! (is-eq tx-sender (get owner deployment)) ERR-NOT-AUTHORIZED)
    (asserts! (> yaml-lines u0) ERR-INVALID-INPUT)
    (asserts! (> code-lines u0) ERR-INVALID-INPUT)
    
    ;; Update deployment
    (map-set deployments
      { service-name: service-name }
      (merge deployment {
        yaml-lines: yaml-lines,
        code-lines: code-lines,
        ratio: ratio,
        last-updated: current-block
      })
    )
    
    ;; Update version
    (map-set deployment-versions
      { service-name: service-name }
      { current-version: new-version }
    )
    
    ;; Add to history
    (map-set deployment-history
      { service-name: service-name, version: new-version }
      {
        yaml-lines: yaml-lines,
        code-lines: code-lines,
        ratio: ratio,
        timestamp: current-block
      }
    )
    
    ;; Update alerts
    (unwrap-panic (check-and-set-alert service-name ratio))
    
    (ok ratio)
  )
)

;; Remove a deployment (only by owner)
(define-public (remove-deployment (service-name (string-ascii 64)))
  (let
    (
      (deployment (unwrap! (map-get? deployments { service-name: service-name }) ERR-DEPLOYMENT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get owner deployment)) ERR-NOT-AUTHORIZED)
    
    ;; Update global stats
    (var-set total-deployments (- (var-get total-deployments) u1))
    (var-set total-yaml-lines (- (var-get total-yaml-lines) (get yaml-lines deployment)))
    (var-set total-code-lines (- (var-get total-code-lines) (get code-lines deployment)))
    
    ;; Remove from maps
    (map-delete deployments { service-name: service-name })
    (map-delete alert-status { service-name: service-name })
    
    (ok true)
  )
)

;; Private function to check and set alert levels
(define-private (check-and-set-alert (service-name (string-ascii 64)) (ratio uint))
  (begin
    (if (>= ratio THRESHOLD-CRITICAL)
      (map-set alert-status
        { service-name: service-name }
        {
          alert-level: "CRITICAL",
          triggered: true,
          message: "Configuration exceeds code by 100x! Consider simplification."
        }
      )
      (if (>= ratio THRESHOLD-DANGER)
        (map-set alert-status
          { service-name: service-name }
          {
            alert-level: "DANGER",
            triggered: true,
            message: "Configuration exceeds code by 50x! Review architecture."
          }
        )
        (if (>= ratio THRESHOLD-WARNING)
          (map-set alert-status
            { service-name: service-name }
            {
              alert-level: "WARNING",
              triggered: true,
              message: "Configuration exceeds code by 10x. Monitor closely."
            }
          )
          (map-set alert-status
            { service-name: service-name }
            {
              alert-level: "NORMAL",
              triggered: false,
              message: "Deployment ratio is within acceptable range."
            }
          )
        )
      )
    )
    (ok true)
  )
)

;; read only functions

;; Get deployment information
(define-read-only (get-deployment (service-name (string-ascii 64)))
  (map-get? deployments { service-name: service-name })
)

;; Get alert status
(define-read-only (get-alert-status (service-name (string-ascii 64)))
  (map-get? alert-status { service-name: service-name })
)

;; Get deployment history
(define-read-only (get-deployment-history (service-name (string-ascii 64)) (version uint))
  (map-get? deployment-history { service-name: service-name, version: version })
)

;; Get current version
(define-read-only (get-current-version (service-name (string-ascii 64)))
  (map-get? deployment-versions { service-name: service-name })
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-deployments: (var-get total-deployments),
    total-yaml-lines: (var-get total-yaml-lines),
    total-code-lines: (var-get total-code-lines),
    average-ratio: (if (> (var-get total-code-lines) u0)
                     (/ (var-get total-yaml-lines) (var-get total-code-lines))
                     u0)
  })
)

;; Calculate ratio between yaml and code lines
(define-read-only (calculate-ratio (yaml-lines uint) (code-lines uint))
  (if (> code-lines u0)
    (/ yaml-lines code-lines)
    u0
  )
)

;; Check if ratio exceeds threshold
(define-read-only (is-ratio-critical (ratio uint))
  (>= ratio THRESHOLD-CRITICAL)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)

