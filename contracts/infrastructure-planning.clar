;; infrastructure-planning
;; Smart contract for managing green infrastructure project planning and community coordination

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-already-exists (err u302))
(define-constant err-unauthorized (err u303))
(define-constant err-invalid-params (err u304))
(define-constant err-insufficient-funds (err u305))
(define-constant err-voting-closed (err u306))
(define-constant err-already-voted (err u307))
(define-constant min-proposal-budget u1000) ;; Minimum budget in microSTX
(define-constant max-proposal-budget u10000000) ;; Maximum budget in microSTX
(define-constant voting-period-blocks u1440) ;; ~10 days
(define-constant min-votes-required u3)

;; data vars
(define-data-var next-project-id uint u1)
(define-data-var next-stakeholder-id uint u1)
(define-data-var total-approved-budget uint u0)
(define-data-var system-active bool true)

;; data maps
(define-map stakeholders
  { stakeholder-id: uint }
  {
    wallet: principal,
    name: (string-ascii 50),
    stakeholder-type: (string-ascii 30),
    contact-info: (string-ascii 100),
    expertise: (string-ascii 100),
    registration-date: uint,
    voting-power: uint,
    active: bool
  }
)

(define-map stakeholder-wallet-to-id
  { wallet: principal }
  { stakeholder-id: uint }
)

(define-map infrastructure-projects
  { project-id: uint }
  {
    proposer: uint,
    project-name: (string-ascii 100),
    project-type: (string-ascii 30),
    description: (string-ascii 500),
    location: (string-ascii 200),
    estimated-budget: uint,
    timeline-months: uint,
    environmental-impact: (string-ascii 300),
    technical-specs: (string-ascii 400),
    proposal-date: uint,
    voting-end-date: uint,
    status: (string-ascii 20),
    votes-for: uint,
    votes-against: uint,
    total-voters: uint
  }
)

(define-map project-votes
  { project-id: uint, stakeholder-id: uint }
  {
    vote: bool,
    vote-date: uint,
    comments: (string-ascii 200)
  }
)

(define-map project-milestones
  { project-id: uint, milestone-id: uint }
  {
    milestone-name: (string-ascii 100),
    description: (string-ascii 300),
    target-date: uint,
    completion-date: (optional uint),
    status: (string-ascii 20),
    budget-allocated: uint,
    actual-cost: (optional uint)
  }
)

(define-map resource-allocations
  { project-id: uint, resource-type: (string-ascii 30) }
  {
    resource-name: (string-ascii 50),
    quantity-needed: uint,
    quantity-allocated: uint,
    unit-cost: uint,
    supplier: (string-ascii 100),
    delivery-date: (optional uint)
  }
)

(define-map environmental-assessments
  { project-id: uint, assessment-date: uint }
  {
    assessor: uint,
    water-quality-impact: uint,
    biodiversity-score: uint,
    carbon-reduction: uint,
    flood-mitigation: uint,
    community-benefit: uint,
    overall-score: uint,
    recommendations: (string-ascii 400)
  }
)

;; public functions

;; Register stakeholder in the system
(define-public (register-stakeholder
  (name (string-ascii 50))
  (stakeholder-type (string-ascii 30))
  (contact-info (string-ascii 100))
  (expertise (string-ascii 100))
)
  (let (
    (stakeholder-id (var-get next-stakeholder-id))
  )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (> (len name) u0) err-invalid-params)
    (asserts! (is-none (map-get? stakeholder-wallet-to-id { wallet: tx-sender })) err-already-exists)
    
    (map-set stakeholders
      { stakeholder-id: stakeholder-id }
      {
        wallet: tx-sender,
        name: name,
        stakeholder-type: stakeholder-type,
        contact-info: contact-info,
        expertise: expertise,
        registration-date: burn-block-height,
        voting-power: u1,
        active: true
      }
    )
    
    (map-set stakeholder-wallet-to-id
      { wallet: tx-sender }
      { stakeholder-id: stakeholder-id }
    )
    
    (var-set next-stakeholder-id (+ stakeholder-id u1))
    (ok stakeholder-id)
  )
)

;; Submit infrastructure project proposal
(define-public (submit-project-proposal
  (project-name (string-ascii 100))
  (project-type (string-ascii 30))
  (description (string-ascii 500))
  (location (string-ascii 200))
  (estimated-budget uint)
  (timeline-months uint)
  (environmental-impact (string-ascii 300))
  (technical-specs (string-ascii 400))
)
  (let (
    (project-id (var-get next-project-id))
    (stakeholder-lookup (unwrap! (map-get? stakeholder-wallet-to-id { wallet: tx-sender }) err-unauthorized))
    (proposer-id (get stakeholder-id stakeholder-lookup))
    (voting-end-date (+ burn-block-height voting-period-blocks))
  )
    (asserts! (var-get system-active) err-unauthorized)
    (asserts! (>= estimated-budget min-proposal-budget) err-invalid-params)
    (asserts! (<= estimated-budget max-proposal-budget) err-invalid-params)
    (asserts! (> timeline-months u0) err-invalid-params)
    (asserts! (<= timeline-months u36) err-invalid-params)
    
    (map-set infrastructure-projects
      { project-id: project-id }
      {
        proposer: proposer-id,
        project-name: project-name,
        project-type: project-type,
        description: description,
        location: location,
        estimated-budget: estimated-budget,
        timeline-months: timeline-months,
        environmental-impact: environmental-impact,
        technical-specs: technical-specs,
        proposal-date: burn-block-height,
        voting-end-date: voting-end-date,
        status: "voting",
        votes-for: u0,
        votes-against: u0,
        total-voters: u0
      }
    )
    
    (var-set next-project-id (+ project-id u1))
    (ok project-id)
  )
)

;; Vote on project proposal
(define-public (vote-on-project
  (project-id uint)
  (vote bool)
  (comments (string-ascii 200))
)
  (let (
    (project-data (unwrap! (map-get? infrastructure-projects { project-id: project-id }) err-not-found))
    (stakeholder-lookup (unwrap! (map-get? stakeholder-wallet-to-id { wallet: tx-sender }) err-unauthorized))
    (stakeholder-id (get stakeholder-id stakeholder-lookup))
    (stakeholder-data (unwrap! (map-get? stakeholders { stakeholder-id: stakeholder-id }) err-not-found))
  )
    (asserts! (get active stakeholder-data) err-unauthorized)
    (asserts! (is-eq (get status project-data) "voting") err-voting-closed)
    (asserts! (<= burn-block-height (get voting-end-date project-data)) err-voting-closed)
    (asserts! (is-none (map-get? project-votes { project-id: project-id, stakeholder-id: stakeholder-id })) err-already-voted)
    
    ;; Record vote
    (map-set project-votes
      { project-id: project-id, stakeholder-id: stakeholder-id }
      {
        vote: vote,
        vote-date: burn-block-height,
        comments: comments
      }
    )
    
    ;; Update project vote counts
    (let (
      (new-votes-for (if vote (+ (get votes-for project-data) (get voting-power stakeholder-data)) (get votes-for project-data)))
      (new-votes-against (if vote (get votes-against project-data) (+ (get votes-against project-data) (get voting-power stakeholder-data))))
      (new-total-voters (+ (get total-voters project-data) u1))
    )
      (map-set infrastructure-projects
        { project-id: project-id }
        (merge project-data {
          votes-for: new-votes-for,
          votes-against: new-votes-against,
          total-voters: new-total-voters
        })
      )
      (ok true)
    )
  )
)

;; Finalize project voting and determine approval
(define-public (finalize-project-voting (project-id uint))
  (let (
    (project-data (unwrap! (map-get? infrastructure-projects { project-id: project-id }) err-not-found))
    (votes-for (get votes-for project-data))
    (votes-against (get votes-against project-data))
    (total-voters (get total-voters project-data))
  )
    (asserts! (or (is-eq tx-sender contract-owner)
                  (> burn-block-height (get voting-end-date project-data)))
               err-unauthorized)
    (asserts! (is-eq (get status project-data) "voting") err-invalid-params)
    (asserts! (>= total-voters min-votes-required) err-invalid-params)
    
    (let (
      (approved (> votes-for votes-against))
      (new-status (if approved "approved" "rejected"))
    )
      (map-set infrastructure-projects
        { project-id: project-id }
        (merge project-data { status: new-status })
      )
      
      ;; Update total approved budget if project is approved
      (if approved
        (var-set total-approved-budget (+ (var-get total-approved-budget) (get estimated-budget project-data)))
        true
      )
      
      (ok approved)
    )
  )
)

;; Add project milestone
(define-public (add-project-milestone
  (project-id uint)
  (milestone-id uint)
  (milestone-name (string-ascii 100))
  (description (string-ascii 300))
  (target-date uint)
  (budget-allocated uint)
)
  (let (
    (project-data (unwrap! (map-get? infrastructure-projects { project-id: project-id }) err-not-found))
  )
    (asserts! (or (is-eq tx-sender contract-owner)
                  (is-eq tx-sender (get wallet (unwrap! (map-get? stakeholders { stakeholder-id: (get proposer project-data) }) err-not-found))))
               err-unauthorized)
    (asserts! (is-eq (get status project-data) "approved") err-unauthorized)
    
    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      {
        milestone-name: milestone-name,
        description: description,
        target-date: target-date,
        completion-date: none,
        status: "planned",
        budget-allocated: budget-allocated,
        actual-cost: none
      }
    )
    
    (ok true)
  )
)

;; Record environmental assessment
(define-public (record-environmental-assessment
  (project-id uint)
  (water-quality-impact uint)
  (biodiversity-score uint)
  (carbon-reduction uint)
  (flood-mitigation uint)
  (community-benefit uint)
  (recommendations (string-ascii 400))
)
  (let (
    (project-data (unwrap! (map-get? infrastructure-projects { project-id: project-id }) err-not-found))
    (stakeholder-lookup (unwrap! (map-get? stakeholder-wallet-to-id { wallet: tx-sender }) err-unauthorized))
    (assessor-id (get stakeholder-id stakeholder-lookup))
    (overall-score (/ (+ water-quality-impact biodiversity-score carbon-reduction flood-mitigation community-benefit) u5))
    (assessment-date burn-block-height)
  )
    (asserts! (or (is-eq (get status project-data) "approved")
                  (is-eq (get status project-data) "in-progress"))
               err-unauthorized)
    (asserts! (<= water-quality-impact u10) err-invalid-params)
    (asserts! (<= biodiversity-score u10) err-invalid-params)
    
    (map-set environmental-assessments
      { project-id: project-id, assessment-date: assessment-date }
      {
        assessor: assessor-id,
        water-quality-impact: water-quality-impact,
        biodiversity-score: biodiversity-score,
        carbon-reduction: carbon-reduction,
        flood-mitigation: flood-mitigation,
        community-benefit: community-benefit,
        overall-score: overall-score,
        recommendations: recommendations
      }
    )
    
    (ok assessment-date)
  )
)

;; Update stakeholder voting power (admin only)
(define-public (update-voting-power
  (stakeholder-id uint)
  (new-voting-power uint)
)
  (let (
    (stakeholder-data (unwrap! (map-get? stakeholders { stakeholder-id: stakeholder-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-voting-power u5) err-invalid-params)
    
    (map-set stakeholders
      { stakeholder-id: stakeholder-id }
      (merge stakeholder-data { voting-power: new-voting-power })
    )
    
    (ok true)
  )
)

;; read only functions

;; Get stakeholder information
(define-read-only (get-stakeholder (stakeholder-id uint))
  (map-get? stakeholders { stakeholder-id: stakeholder-id })
)

;; Get stakeholder ID by wallet
(define-read-only (get-stakeholder-id (wallet principal))
  (map-get? stakeholder-wallet-to-id { wallet: wallet })
)

;; Get project information
(define-read-only (get-project (project-id uint))
  (map-get? infrastructure-projects { project-id: project-id })
)

;; Get project vote
(define-read-only (get-project-vote (project-id uint) (stakeholder-id uint))
  (map-get? project-votes { project-id: project-id, stakeholder-id: stakeholder-id })
)

;; Get project milestone
(define-read-only (get-project-milestone (project-id uint) (milestone-id uint))
  (map-get? project-milestones { project-id: project-id, milestone-id: milestone-id })
)

;; Get environmental assessment
(define-read-only (get-environmental-assessment (project-id uint) (assessment-date uint))
  (map-get? environmental-assessments { project-id: project-id, assessment-date: assessment-date })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-stakeholders: (- (var-get next-stakeholder-id) u1),
    total-projects: (- (var-get next-project-id) u1),
    total-approved-budget: (var-get total-approved-budget),
    system-active: (var-get system-active)
  }
)

;; private functions

;; Calculate project priority score based on various factors
(define-private (calculate-project-priority
  (environmental-score uint)
  (community-benefit uint)
  (flood-mitigation uint)
  (budget uint)
)
  (let (
    (environmental-weight (* environmental-score u3))
    (community-weight (* community-benefit u2))
    (flood-weight (* flood-mitigation u3))
    (budget-factor (if (<= budget u5000000) u2 u1))
    (base-score (+ environmental-weight community-weight flood-weight))
  )
    (* base-score budget-factor)
  )
)

