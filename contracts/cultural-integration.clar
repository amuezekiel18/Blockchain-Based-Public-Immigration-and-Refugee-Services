;; Cultural Integration Program Contract
;; Manages community programs helping immigrants adapt to local customs

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u500))
(define-constant ERR-INVALID-INPUT (err u501))
(define-constant ERR-NOT-FOUND (err u502))
(define-constant ERR-ALREADY-EXISTS (err u503))
(define-constant ERR-PROGRAM-FULL (err u504))

;; Program status constants
(define-constant PROGRAM-ACTIVE u1)
(define-constant PROGRAM-COMPLETED u2)
(define-constant PROGRAM-CANCELLED u3)

;; Participation status constants
(define-constant PARTICIPATION-ENROLLED u1)
(define-constant PARTICIPATION-ACTIVE u2)
(define-constant PARTICIPATION-COMPLETED u3)
(define-constant PARTICIPATION-DROPPED u4)

;; Integration milestone levels
(define-constant MILESTONE-BASIC u1)
(define-constant MILESTONE-INTERMEDIATE u2)
(define-constant MILESTONE-ADVANCED u3)
(define-constant MILESTONE-INTEGRATED u4)

;; Data Variables
(define-data-var next-program-id uint u1)
(define-data-var next-participation-id uint u1)
(define-data-var next-mentorship-id uint u1)

;; Data Maps
(define-map cultural-programs
  { program-id: uint }
  {
    program-name: (string-ascii 100),
    coordinator: principal,
    description: (string-ascii 500),
    program-type: (string-ascii 50),
    max-participants: uint,
    current-participants: uint,
    start-date: uint,
    end-date: uint,
    status: uint,
    location: (string-ascii 100)
  }
)

(define-map program-participations
  { participation-id: uint }
  {
    participant: principal,
    program-id: uint,
    enrollment-date: uint,
    status: uint,
    progress-level: uint,
    attendance-count: uint,
    completion-date: (optional uint),
    feedback-score: uint
  }
)

(define-map mentorship-pairings
  { mentorship-id: uint }
  {
    mentee: principal,
    mentor: principal,
    pairing-date: uint,
    status: uint,
    meeting-frequency: uint,
    progress-notes: (string-ascii 500),
    cultural-focus: (string-ascii 100)
  }
)

(define-map integration-milestones
  { participant: principal }
  {
    current-level: uint,
    milestones-achieved: (list 10 uint),
    last-assessment: uint,
    next-goal: (string-ascii 200),
    support-needed: (string-ascii 300)
  }
)

(define-map user-roles
  { user: principal }
  { role: (string-ascii 20) }
)

(define-map participant-programs
  { participant: principal }
  { program-ids: (list 20 uint) }
)

(define-map program-participants
  { program-id: uint }
  { participant-ids: (list 100 uint) }
)

;; Authorization Functions
(define-private (is-admin (user principal))
  (is-eq user CONTRACT-OWNER)
)

(define-private (is-coordinator (user principal))
  (match (map-get? user-roles { user: user })
    role-data (is-eq (get role role-data) "coordinator")
    false
  )
)

(define-private (is-mentor (user principal))
  (match (map-get? user-roles { user: user })
    role-data (is-eq (get role role-data) "mentor")
    false
  )
)

(define-private (is-authorized-staff (user principal))
  (or (is-admin user) (is-coordinator user) (is-mentor user))
)

;; Public Functions

;; Set user role
(define-public (set-user-role (user principal) (role (string-ascii 20)))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq role "coordinator") (is-eq role "mentor") (is-eq role "admin")) ERR-INVALID-INPUT)
    (ok (map-set user-roles { user: user } { role: role }))
  )
)

;; Create cultural integration program
(define-public (create-cultural-program
  (program-name (string-ascii 100))
  (description (string-ascii 500))
  (program-type (string-ascii 50))
  (max-participants uint)
  (start-date uint)
  (end-date uint)
  (location (string-ascii 100)))
  (let
    (
      (program-id (var-get next-program-id))
    )
    (asserts! (is-authorized-staff tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len program-name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)
    (asserts! (> (len program-type) u0) ERR-INVALID-INPUT)
    (asserts! (and (> max-participants u0) (<= max-participants u100)) ERR-INVALID-INPUT)
    (asserts! (> end-date start-date) ERR-INVALID-INPUT)
    (asserts! (> (len location) u0) ERR-INVALID-INPUT)

    (map-set cultural-programs
      { program-id: program-id }
      {
        program-name: program-name,
        coordinator: tx-sender,
        description: description,
        program-type: program-type,
        max-participants: max-participants,
        current-participants: u0,
        start-date: start-date,
        end-date: end-date,
        status: PROGRAM-ACTIVE,
        location: location
      }
    )

    (map-set program-participants
      { program-id: program-id }
      { participant-ids: (list) }
    )

    (var-set next-program-id (+ program-id u1))
    (ok program-id)
  )
)

;; Join cultural program
(define-public (join-cultural-program (program-id uint))
  (let
    (
      (program (unwrap! (map-get? cultural-programs { program-id: program-id }) ERR-NOT-FOUND))
      (participation-id (var-get next-participation-id))
      (current-participants-list (default-to (list) (get participant-ids (map-get? program-participants { program-id: program-id }))))
      (participant-programs-list (default-to (list) (get program-ids (map-get? participant-programs { participant: tx-sender }))))
    )
    (asserts! (is-eq (get status program) PROGRAM-ACTIVE) ERR-INVALID-INPUT)
    (asserts! (< (get current-participants program) (get max-participants program)) ERR-PROGRAM-FULL)
    (asserts! (>= (get start-date program) block-height) ERR-INVALID-INPUT)

    ;; Create participation record
    (map-set program-participations
      { participation-id: participation-id }
      {
        participant: tx-sender,
        program-id: program-id,
        enrollment-date: block-height,
        status: PARTICIPATION-ENROLLED,
        progress-level: u1,
        attendance-count: u0,
        completion-date: none,
        feedback-score: u0
      }
    )

    ;; Update program participant count
    (map-set cultural-programs
      { program-id: program-id }
      (merge program { current-participants: (+ (get current-participants program) u1) })
    )

    ;; Update participant's program list
    (map-set participant-programs
      { participant: tx-sender }
      { program-ids: (unwrap! (as-max-len? (append participant-programs-list program-id) u20) ERR-INVALID-INPUT) }
    )

    ;; Update program's participant list
    (map-set program-participants
      { program-id: program-id }
      { participant-ids: (unwrap! (as-max-len? (append current-participants-list participation-id) u100) ERR-PROGRAM-FULL) }
    )

    (var-set next-participation-id (+ participation-id u1))
    (ok participation-id)
  )
)

;; Create mentorship pairing
(define-public (create-mentorship-pairing
  (mentee principal)
  (mentor principal)
  (meeting-frequency uint)
  (cultural-focus (string-ascii 100)))
  (let
    (
      (mentorship-id (var-get next-mentorship-id))
    )
    (asserts! (is-authorized-staff tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq mentee mentor)) ERR-INVALID-INPUT)
    (asserts! (and (> meeting-frequency u0) (<= meeting-frequency u30)) ERR-INVALID-INPUT)
    (asserts! (> (len cultural-focus) u0) ERR-INVALID-INPUT)

    (map-set mentorship-pairings
      { mentorship-id: mentorship-id }
      {
        mentee: mentee,
        mentor: mentor,
        pairing-date: block-height,
        status: u1,
        meeting-frequency: meeting-frequency,
        progress-notes: "",
        cultural-focus: cultural-focus
      }
    )

    (var-set next-mentorship-id (+ mentorship-id u1))
    (ok mentorship-id)
  )
)

;; Update integration milestones
(define-public (update-integration-milestones
  (participant principal)
  (current-level uint)
  (milestone-achieved uint)
  (next-goal (string-ascii 200))
  (support-needed (string-ascii 300)))
  (let
    (
      (current-milestones (default-to { current-level: u1, milestones-achieved: (list), last-assessment: u0, next-goal: "", support-needed: "" }
                                     (map-get? integration-milestones { participant: participant })))
      (updated-milestones (unwrap! (as-max-len? (append (get milestones-achieved current-milestones) milestone-achieved) u10) ERR-INVALID-INPUT))
    )
    (asserts! (is-authorized-staff tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= current-level u1) (<= current-level u4)) ERR-INVALID-INPUT)
    (asserts! (and (>= milestone-achieved u1) (<= milestone-achieved u4)) ERR-INVALID-INPUT)
    (asserts! (< (len next-goal) u201) ERR-INVALID-INPUT)
    (asserts! (< (len support-needed) u301) ERR-INVALID-INPUT)

    (ok (map-set integration-milestones
      { participant: participant }
      {
        current-level: current-level,
        milestones-achieved: updated-milestones,
        last-assessment: block-height,
        next-goal: next-goal,
        support-needed: support-needed
      }
    ))
  )
)

;; Update participation progress
(define-public (update-participation-progress
  (participation-id uint)
  (progress-level uint)
  (attendance-count uint)
  (feedback-score uint))
  (let
    (
      (participation (unwrap! (map-get? program-participations { participation-id: participation-id }) ERR-NOT-FOUND))
      (program (unwrap! (map-get? cultural-programs { program-id: (get program-id participation) }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get coordinator program)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= progress-level u1) (<= progress-level u4)) ERR-INVALID-INPUT)
    (asserts! (<= feedback-score u10) ERR-INVALID-INPUT)

    (ok (map-set program-participations
      { participation-id: participation-id }
      (merge participation {
        progress-level: progress-level,
        attendance-count: attendance-count,
        feedback-score: feedback-score,
        status: (if (>= progress-level u4) PARTICIPATION-COMPLETED PARTICIPATION-ACTIVE)
      })
    ))
  )
)

;; Read-only functions
(define-read-only (get-cultural-program (program-id uint))
  (map-get? cultural-programs { program-id: program-id })
)

(define-read-only (get-program-participation (participation-id uint))
  (map-get? program-participations { participation-id: participation-id })
)

(define-read-only (get-mentorship-pairing (mentorship-id uint))
  (map-get? mentorship-pairings { mentorship-id: mentorship-id })
)

(define-read-only (get-integration-milestones (participant principal))
  (map-get? integration-milestones { participant: participant })
)

(define-read-only (get-participant-programs (participant principal))
  (map-get? participant-programs { participant: participant })
)

(define-read-only (get-program-participants (program-id uint))
  (map-get? program-participants { program-id: program-id })
)

(define-read-only (get-user-role (user principal))
  (map-get? user-roles { user: user })
)
