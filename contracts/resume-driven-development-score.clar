;; title: resume-driven-development-score
;; version: 1.0.0
;; summary: Calculates tech choices based on LinkedIn appeal rather than project needs
;; description: A satirical smart contract that evaluates technology decisions using
;;              a sophisticated scoring algorithm prioritizing buzzwords and trends

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-TECH-NOT-FOUND (err u201))
(define-constant ERR-INVALID-SCORE (err u202))
(define-constant ERR-ALREADY-EXISTS (err u203))
(define-constant ERR-INVALID-INPUT (err u204))
(define-constant ERR-PROJECT-NOT-FOUND (err u205))

;; Base scores for different technology categories
(define-constant SCORE-BLOCKCHAIN u95)
(define-constant SCORE-AI-ML u90)
(define-constant SCORE-MICROSERVICES u85)
(define-constant SCORE-KUBERNETES u80)
(define-constant SCORE-SERVERLESS u75)
(define-constant SCORE-GRAPHQL u70)
(define-constant SCORE-RUST u85)
(define-constant SCORE-LEGACY u10)

;; Buzzword multipliers
(define-constant MULTIPLIER-CLOUD-NATIVE u2)
(define-constant MULTIPLIER-WEB3 u3)
(define-constant MULTIPLIER-QUANTUM u5)

;; data vars
(define-data-var total-technologies uint u0)
(define-data-var total-projects uint u0)
(define-data-var highest-score uint u0)
(define-data-var most-buzzworthy-tech (string-ascii 64) "")

;; data maps
;; Stores technology information and LinkedIn appeal score
(define-map technologies
  { tech-name: (string-ascii 64) }
  {
    base-score: uint,
    buzzword-count: uint,
    linkedin-mentions: uint,
    trend-score: uint,
    category: (string-ascii 32),
    added-by: principal,
    timestamp: uint
  }
)

;; Tracks projects and their technology stacks
(define-map projects
  { project-name: (string-ascii 64) }
  {
    tech-stack: (list 10 (string-ascii 64)),
    total-score: uint,
    buzzword-density: uint,
    owner: principal,
    created-at: uint,
    last-updated: uint
  }
)

;; Stores resume impact scores for developers
(define-map developer-scores
  { developer: principal }
  {
    total-score: uint,
    project-count: uint,
    buzzword-mastery: uint,
    trend-following-score: uint
  }
)

;; Technology trend tracking
(define-map tech-trends
  { year: uint, tech-name: (string-ascii 64) }
  {
    popularity: uint,
    job-postings: uint,
    hype-level: uint
  }
)

;; Buzzword dictionary mapping
(define-map buzzword-scores
  { buzzword: (string-ascii 32) }
  { impact-score: uint }
)

;; public functions

;; Register a new technology with its resume appeal metrics
(define-public (register-technology 
               (tech-name (string-ascii 64))
               (base-score uint)
               (category (string-ascii 32))
               (linkedin-mentions uint))
  (let
    (
      (current-block stacks-block-height)
    )
    ;; Validate inputs
    (asserts! (<= base-score u100) ERR-INVALID-SCORE)
    (asserts! (is-none (map-get? technologies { tech-name: tech-name })) ERR-ALREADY-EXISTS)
    
    ;; Calculate trend score based on LinkedIn mentions
    (let
      (
        (trend-score (calculate-trend-score linkedin-mentions))
      )
      ;; Store technology data
      (map-set technologies
        { tech-name: tech-name }
        {
          base-score: base-score,
          buzzword-count: u0,
          linkedin-mentions: linkedin-mentions,
          trend-score: trend-score,
          category: category,
          added-by: tx-sender,
          timestamp: current-block
        }
      )
      
      ;; Update global stats
      (var-set total-technologies (+ (var-get total-technologies) u1))
      
      ;; Check if this is the highest scoring tech
      (if (> base-score (var-get highest-score))
        (begin
          (var-set highest-score base-score)
          (var-set most-buzzworthy-tech tech-name)
        )
        false
      )
      
      (ok trend-score)
    )
  )
)

;; Create a project with a technology stack
(define-public (create-project
               (project-name (string-ascii 64))
               (tech-stack (list 10 (string-ascii 64))))
  (let
    (
      (current-block stacks-block-height)
      (total-score (calculate-stack-score tech-stack))
      (buzzword-count (get-buzzword-count tech-stack))
    )
    ;; Validate
    (asserts! (is-none (map-get? projects { project-name: project-name })) ERR-ALREADY-EXISTS)
    (asserts! (> (len tech-stack) u0) ERR-INVALID-INPUT)
    
    ;; Store project
    (map-set projects
      { project-name: project-name }
      {
        tech-stack: tech-stack,
        total-score: total-score,
        buzzword-density: buzzword-count,
        owner: tx-sender,
        created-at: current-block,
        last-updated: current-block
      }
    )
    
    ;; Update developer score
    (unwrap-panic (update-developer-score tx-sender total-score))
    
    ;; Update global stats
    (var-set total-projects (+ (var-get total-projects) u1))
    
    (ok total-score)
  )
)

;; Update project technology stack
(define-public (update-project-stack
               (project-name (string-ascii 64))
               (tech-stack (list 10 (string-ascii 64))))
  (let
    (
      (project (unwrap! (map-get? projects { project-name: project-name }) ERR-PROJECT-NOT-FOUND))
      (new-score (calculate-stack-score tech-stack))
      (buzzword-count (get-buzzword-count tech-stack))
      (current-block stacks-block-height)
    )
    ;; Validate ownership
    (asserts! (is-eq tx-sender (get owner project)) ERR-NOT-AUTHORIZED)
    
    ;; Update project
    (map-set projects
      { project-name: project-name }
      (merge project {
        tech-stack: tech-stack,
        total-score: new-score,
        buzzword-density: buzzword-count,
        last-updated: current-block
      })
    )
    
    (ok new-score)
  )
)

;; Add buzzword to the scoring system
(define-public (add-buzzword (buzzword (string-ascii 32)) (impact-score uint))
  (begin
    (asserts! (<= impact-score u100) ERR-INVALID-SCORE)
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set buzzword-scores
      { buzzword: buzzword }
      { impact-score: impact-score }
    )
    
    (ok true)
  )
)

;; Record technology trend data
(define-public (record-tech-trend
               (year uint)
               (tech-name (string-ascii 64))
               (popularity uint)
               (job-postings uint))
  (let
    (
      (hype-level (calculate-hype-level popularity job-postings))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set tech-trends
      { year: year, tech-name: tech-name }
      {
        popularity: popularity,
        job-postings: job-postings,
        hype-level: hype-level
      }
    )
    
    (ok hype-level)
  )
)

;; Private function to update developer score
(define-private (update-developer-score (developer principal) (score-increase uint))
  (let
    (
      (current-data (default-to 
                     { total-score: u0, project-count: u0, buzzword-mastery: u0, trend-following-score: u0 }
                     (map-get? developer-scores { developer: developer })))
    )
    (map-set developer-scores
      { developer: developer }
      {
        total-score: (+ (get total-score current-data) score-increase),
        project-count: (+ (get project-count current-data) u1),
        buzzword-mastery: (calculate-buzzword-mastery (+ (get project-count current-data) u1)),
        trend-following-score: (+ (get trend-following-score current-data) (/ score-increase u10))
      }
    )
    (ok true)
  )
)

;; read only functions

;; Get technology information
(define-read-only (get-technology (tech-name (string-ascii 64)))
  (map-get? technologies { tech-name: tech-name })
)

;; Get project information
(define-read-only (get-project (project-name (string-ascii 64)))
  (map-get? projects { project-name: project-name })
)

;; Get developer score
(define-read-only (get-developer-score (developer principal))
  (map-get? developer-scores { developer: developer })
)

;; Get buzzword score
(define-read-only (get-buzzword-score (buzzword (string-ascii 32)))
  (map-get? buzzword-scores { buzzword: buzzword })
)

;; Get technology trend
(define-read-only (get-tech-trend (year uint) (tech-name (string-ascii 64)))
  (map-get? tech-trends { year: year, tech-name: tech-name })
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-technologies: (var-get total-technologies),
    total-projects: (var-get total-projects),
    highest-score: (var-get highest-score),
    most-buzzworthy: (var-get most-buzzworthy-tech)
  })
)

;; Calculate total score for a technology stack
(define-read-only (calculate-stack-score (tech-stack (list 10 (string-ascii 64))))
  (fold calculate-tech-score tech-stack u0)
)

;; Helper function for fold operation
(define-private (calculate-tech-score (tech-name (string-ascii 64)) (accumulated-score uint))
  (let
    (
      (tech-data (map-get? technologies { tech-name: tech-name }))
    )
    (match tech-data
      tech-info (+ accumulated-score (get base-score tech-info))
      accumulated-score
    )
  )
)

;; Calculate trend score based on LinkedIn mentions
(define-read-only (calculate-trend-score (linkedin-mentions uint))
  (if (>= linkedin-mentions u10000)
    u95
    (if (>= linkedin-mentions u5000)
      u80
      (if (>= linkedin-mentions u1000)
        u60
        (if (>= linkedin-mentions u100)
          u40
          u20
        )
      )
    )
  )
)

;; Count buzzwords in tech stack (simplified)
(define-read-only (get-buzzword-count (tech-stack (list 10 (string-ascii 64))))
  (len tech-stack)
)

;; Calculate hype level
(define-read-only (calculate-hype-level (popularity uint) (job-postings uint))
  (/ (+ popularity job-postings) u2)
)

;; Calculate buzzword mastery based on project count
(define-read-only (calculate-buzzword-mastery (project-count uint))
  (if (>= project-count u10)
    u100
    (* project-count u10)
  )
)

;; Determine if a tech choice is resume-worthy
(define-read-only (is-resume-worthy (tech-name (string-ascii 64)))
  (let
    (
      (tech-data (map-get? technologies { tech-name: tech-name }))
    )
    (match tech-data
      tech-info (>= (get base-score tech-info) u70)
      false
    )
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)

