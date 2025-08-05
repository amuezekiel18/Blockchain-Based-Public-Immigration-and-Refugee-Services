;; Language Learning Program Management Contract
;; Coordinates ESL classes and translation services

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-INPUT (err u301))
(define-constant ERR-NOT-FOUND (err u302))
(define-constant ERR-ALREADY-EXISTS (err u303))
(define-constant ERR-CLASS-FULL (err u304))

;; Program status constants
(define-constant PROGRAM-ACTIVE u1)
(define-constant PROGRAM-COMPLETED u2)
(define-constant PROGRAM-CANCELLED u3)

;; Student status constants
(define-constant STUDENT-ENROLLED u1)
(define-constant STUDENT-ACTIVE u2)
(define-constant STUDENT-COMPLETED u3)
(define-constant STUDENT-DROPPED u4)

;; Proficiency levels
(define-constant LEVEL-BEGINNER u1)
(define-constant LEVEL-INTERMEDIATE u2)
(define-constant LEVEL-ADVANCED u3)

;; Data Variables
(define-data-var next-program-id uint u1)
(define-data-var next-enrollment-id uint u1)
(define-data-var next-translation-id uint u1)

;; Data Maps
(define-map language-programs
  { program-id: uint }
  {
    program-name: (string-ascii 100),
    instructor: principal,
    language-focus: (string-ascii 50),
    proficiency-level: uint,
    max-students: uint,
    current-enrollment: uint,
    start-date: uint,
    end-date: uint,
    status: uint,
    schedule: (string-ascii 200)
  }
)

(define-map student-enrollments
  { enrollment-id: uint }
  {
    student: principal,
    program-id: uint,
    enrollment-date: uint,
    status: uint,
    progress-score: uint,
    attendance-rate: uint,
    completion-date: (optional uint)
  }
)

(define-map translation-services
  { translation-id: uint }
  {
    client: principal,
    translator: principal,
    source-language: (string-ascii 30),
    target-language: (string-ascii 30),
    service-type: (string-ascii 50),
    scheduled-date: uint,
    status: uint,
    notes: (string-ascii 300)
  }
)

(define-map user-roles
  { user: principal }
  { role: (string-ascii 20) }
)

(define-map student-programs
  { student: principal }
  { program-ids: (list 20 uint) }
)

(define-map program-students
  { program-id: uint }
  { student-ids: (list 50 uint) }
)

;; Authorization Functions
(define-private (is-admin (user principal))
  (is-eq user CONTRACT-OWNER)
)

(define-private (is-instructor (user principal))
  (match (map-get? user-roles { user: user })
    role-data (is-eq (get role role-data) "instructor")
    false
  )
)

(define-private (is-translator (user principal))
  (match (map-get? user-roles { user: user })
    role-data (is-eq (get role role-data) "translator")
    false
  )
)

(define-private (is-authorized-staff (user principal))
  (or (is-admin user) (is-instructor user) (is-translator user))
)

;; Public Functions

;; Set user role
(define-public (set-user-role (user principal) (role (string-ascii 20)))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq role "instructor") (is-eq role "translator") (is-eq role "admin")) ERR-INVALID-INPUT)
    (ok (map-set user-roles { user: user } { role: role }))
  )
)

;; Create language program
(define-public (create-language-program
  (program-name (string-ascii 100))
  (language-focus (string-ascii 50))
  (proficiency-level uint)
  (max-students uint)
  (start-date uint)
  (end-date uint)
  (schedule (string-ascii 200)))
  (let
    (
      (program-id (var-get next-program-id))
    )
    (asserts! (is-authorized-staff tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len program-name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len language-focus) u0) ERR-INVALID-INPUT)
    (asserts! (and (>= proficiency-level u1) (<= proficiency-level u3)) ERR-INVALID-INPUT)
    (asserts! (and (> max-students u0) (<= max-students u50)) ERR-INVALID-INPUT)
    (asserts! (> end-date start-date) ERR-INVALID-INPUT)
    (asserts! (< (len schedule) u201) ERR-INVALID-INPUT)

    (map-set language-programs
      { program-id: program-id }
      {
        program-name: program-name,
        instructor: tx-sender,
        language-focus: language-focus,
        proficiency-level: proficiency-level,
        max-students: max-students,
        current-enrollment: u0,
        start-date: start-date,
        end-date: end-date,
        status: PROGRAM-ACTIVE,
        schedule: schedule
      }
    )

    (map-set program-students
      { program-id: program-id }
      { student-ids: (list) }
    )

    (var-set next-program-id (+ program-id u1))
    (ok program-id)
  )
)

;; Enroll student in program
(define-public (enroll-student (program-id uint))
  (let
    (
      (program (unwrap! (map-get? language-programs { program-id: program-id }) ERR-NOT-FOUND))
      (enrollment-id (var-get next-enrollment-id))
      (current-students (default-to (list) (get student-ids (map-get? program-students { program-id: program-id }))))
      (student-programs-list (default-to (list) (get program-ids (map-get? student-programs { student: tx-sender }))))
    )
    (asserts! (is-eq (get status program) PROGRAM-ACTIVE) ERR-INVALID-INPUT)
    (asserts! (< (get current-enrollment program) (get max-students program)) ERR-CLASS-FULL)
    (asserts! (>= (get start-date program) block-height) ERR-INVALID-INPUT)

    ;; Create enrollment record
    (map-set student-enrollments
      { enrollment-id: enrollment-id }
      {
        student: tx-sender,
        program-id: program-id,
        enrollment-date: block-height,
        status: STUDENT-ENROLLED,
        progress-score: u0,
        attendance-rate: u0,
        completion-date: none
      }
    )

    ;; Update program enrollment count
    (map-set language-programs
      { program-id: program-id }
      (merge program { current-enrollment: (+ (get current-enrollment program) u1) })
    )

    ;; Update student's program list
    (map-set student-programs
      { student: tx-sender }
      { program-ids: (unwrap! (as-max-len? (append student-programs-list program-id) u20) ERR-INVALID-INPUT) }
    )

    ;; Update program's student list
    (map-set program-students
      { program-id: program-id }
      { student-ids: (unwrap! (as-max-len? (append current-students enrollment-id) u50) ERR-CLASS-FULL) }
    )

    (var-set next-enrollment-id (+ enrollment-id u1))
    (ok enrollment-id)
  )
)

;; Update student progress
(define-public (update-student-progress
  (enrollment-id uint)
  (progress-score uint)
  (attendance-rate uint))
  (let
    (
      (enrollment (unwrap! (map-get? student-enrollments { enrollment-id: enrollment-id }) ERR-NOT-FOUND))
      (program (unwrap! (map-get? language-programs { program-id: (get program-id enrollment) }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get instructor program)) ERR-NOT-AUTHORIZED)
    (asserts! (<= progress-score u100) ERR-INVALID-INPUT)
    (asserts! (<= attendance-rate u100) ERR-INVALID-INPUT)

    (ok (map-set student-enrollments
      { enrollment-id: enrollment-id }
      (merge enrollment {
        progress-score: progress-score,
        attendance-rate: attendance-rate,
        status: (if (>= progress-score u80) STUDENT-COMPLETED STUDENT-ACTIVE)
      })
    ))
  )
)

;; Request translation service
(define-public (request-translation-service
  (source-language (string-ascii 30))
  (target-language (string-ascii 30))
  (service-type (string-ascii 50))
  (scheduled-date uint)
  (notes (string-ascii 300)))
  (let
    (
      (translation-id (var-get next-translation-id))
    )
    (asserts! (> (len source-language) u0) ERR-INVALID-INPUT)
    (asserts! (> (len target-language) u0) ERR-INVALID-INPUT)
    (asserts! (> (len service-type) u0) ERR-INVALID-INPUT)
    (asserts! (> scheduled-date block-height) ERR-INVALID-INPUT)
    (asserts! (< (len notes) u301) ERR-INVALID-INPUT)

    (map-set translation-services
      { translation-id: translation-id }
      {
        client: tx-sender,
        translator: CONTRACT-OWNER,
        source-language: source-language,
        target-language: target-language,
        service-type: service-type,
        scheduled-date: scheduled-date,
        status: u1,
        notes: notes
      }
    )

    (var-set next-translation-id (+ translation-id u1))
    (ok translation-id)
  )
)

;; Read-only functions
(define-read-only (get-language-program (program-id uint))
  (map-get? language-programs { program-id: program-id })
)

(define-read-only (get-student-enrollment (enrollment-id uint))
  (map-get? student-enrollments { enrollment-id: enrollment-id })
)

(define-read-only (get-translation-service (translation-id uint))
  (map-get? translation-services { translation-id: translation-id })
)

(define-read-only (get-student-programs (student principal))
  (map-get? student-programs { student: student })
)

(define-read-only (get-program-students (program-id uint))
  (map-get? program-students { program-id: program-id })
)

(define-read-only (get-user-role (user principal))
  (map-get? user-roles { user: user })
)
