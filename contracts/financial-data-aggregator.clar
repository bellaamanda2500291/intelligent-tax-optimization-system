;; Financial Data Aggregator Contract
;; Manages financial accounts, transactions, and deductible expense tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-unauthorized (err u104))

;; Data Variables
(define-data-var account-nonce uint u0)
(define-data-var transaction-nonce uint u0)

;; Account Types
(define-constant account-type-bank u1)
(define-constant account-type-investment u2)
(define-constant account-type-payroll u3)
(define-constant account-type-retirement u4)

;; Transaction Categories
(define-constant category-income u1)
(define-constant category-expense u2)
(define-constant category-deductible u3)
(define-constant category-investment u4)
(define-constant category-capital-gain u5)

;; Data Maps
(define-map financial-accounts
  { account-id: uint }
  {
    owner: principal,
    account-type: uint,
    institution-name: (string-ascii 100),
    account-number: (string-ascii 50),
    balance: uint,
    is-active: bool,
    created-at: uint
  }
)

(define-map transactions
  { transaction-id: uint }
  {
    account-id: uint,
    category: uint,
    amount: uint,
    description: (string-ascii 200),
    is-deductible: bool,
    tax-year: uint,
    timestamp: uint,
    memo: (string-ascii 500)
  }
)

(define-map deductible-expenses
  { expense-id: uint }
  {
    transaction-id: uint,
    deduction-type: (string-ascii 50),
    amount: uint,
    tax-year: uint,
    documentation-hash: (buff 32)
  }
)

(define-map investment-basis
  { investment-id: uint }
  {
    account-id: uint,
    asset-name: (string-ascii 100),
    purchase-price: uint,
    current-value: uint,
    purchase-date: uint,
    quantity: uint
  }
)

(define-map user-accounts
  { user: principal }
  { account-ids: (list 100 uint) }
)

;; Private Functions
(define-private (is-account-owner (account-id uint) (user principal))
  (match (map-get? financial-accounts { account-id: account-id })
    account (is-eq (get owner account) user)
    false
  )
)

;; Public Functions - Account Management
(define-public (add-financial-account 
    (account-type uint)
    (institution-name (string-ascii 100))
    (account-number (string-ascii 50))
    (initial-balance uint))
  (let
    (
      (account-id (var-get account-nonce))
      (user tx-sender)
    )
    (asserts! (> initial-balance u0) err-invalid-amount)
    (map-set financial-accounts
      { account-id: account-id }
      {
        owner: user,
        account-type: account-type,
        institution-name: institution-name,
        account-number: account-number,
        balance: initial-balance,
        is-active: true,
        created-at: stacks-block-height
      }
    )
    (match (map-get? user-accounts { user: user })
      existing-data
        (map-set user-accounts
          { user: user }
          { account-ids: (unwrap-panic (as-max-len? (append (get account-ids existing-data) account-id) u100)) }
        )
      (map-set user-accounts
        { user: user }
        { account-ids: (list account-id) }
      )
    )
    (var-set account-nonce (+ account-id u1))
    (ok account-id)
  )
)

(define-public (update-account-balance (account-id uint) (new-balance uint))
  (let
    (
      (account (unwrap! (map-get? financial-accounts { account-id: account-id }) err-not-found))
    )
    (asserts! (is-account-owner account-id tx-sender) err-unauthorized)
    (map-set financial-accounts
      { account-id: account-id }
      (merge account { balance: new-balance })
    )
    (ok true)
  )
)

(define-public (deactivate-account (account-id uint))
  (let
    (
      (account (unwrap! (map-get? financial-accounts { account-id: account-id }) err-not-found))
    )
    (asserts! (is-account-owner account-id tx-sender) err-unauthorized)
    (map-set financial-accounts
      { account-id: account-id }
      (merge account { is-active: false })
    )
    (ok true)
  )
)

;; Public Functions - Transaction Management
(define-public (record-transaction
    (account-id uint)
    (category uint)
    (amount uint)
    (description (string-ascii 200))
    (is-deductible bool)
    (tax-year uint)
    (memo (string-ascii 500)))
  (let
    (
      (transaction-id (var-get transaction-nonce))
      (account (unwrap! (map-get? financial-accounts { account-id: account-id }) err-not-found))
    )
    (asserts! (is-account-owner account-id tx-sender) err-unauthorized)
    (asserts! (> amount u0) err-invalid-amount)
    (map-set transactions
      { transaction-id: transaction-id }
      {
        account-id: account-id,
        category: category,
        amount: amount,
        description: description,
        is-deductible: is-deductible,
        tax-year: tax-year,
        timestamp: stacks-block-height,
        memo: memo
      }
    )
    (var-set transaction-nonce (+ transaction-id u1))
    (ok transaction-id)
  )
)

;; Public Functions - Deductible Expense Management
(define-public (add-deductible-expense
    (transaction-id uint)
    (deduction-type (string-ascii 50))
    (amount uint)
    (tax-year uint)
    (documentation-hash (buff 32)))
  (let
    (
      (expense-id transaction-id)
      (transaction (unwrap! (map-get? transactions { transaction-id: transaction-id }) err-not-found))
      (account-id (get account-id transaction))
    )
    (asserts! (is-account-owner account-id tx-sender) err-unauthorized)
    (asserts! (get is-deductible transaction) err-unauthorized)
    (map-set deductible-expenses
      { expense-id: expense-id }
      {
        transaction-id: transaction-id,
        deduction-type: deduction-type,
        amount: amount,
        tax-year: tax-year,
        documentation-hash: documentation-hash
      }
    )
    (ok expense-id)
  )
)

;; Public Functions - Investment Basis Tracking
(define-public (record-investment-basis
    (account-id uint)
    (asset-name (string-ascii 100))
    (purchase-price uint)
    (current-value uint)
    (quantity uint))
  (let
    (
      (investment-id (var-get transaction-nonce))
    )
    (asserts! (is-account-owner account-id tx-sender) err-unauthorized)
    (asserts! (> purchase-price u0) err-invalid-amount)
    (asserts! (> quantity u0) err-invalid-amount)
    (map-set investment-basis
      { investment-id: investment-id }
      {
        account-id: account-id,
        asset-name: asset-name,
        purchase-price: purchase-price,
        current-value: current-value,
        purchase-date: stacks-block-height,
        quantity: quantity
      }
    )
    (var-set transaction-nonce (+ investment-id u1))
    (ok investment-id)
  )
)

(define-public (update-investment-value (investment-id uint) (new-value uint))
  (let
    (
      (investment (unwrap! (map-get? investment-basis { investment-id: investment-id }) err-not-found))
      (account-id (get account-id investment))
    )
    (asserts! (is-account-owner account-id tx-sender) err-unauthorized)
    (map-set investment-basis
      { investment-id: investment-id }
      (merge investment { current-value: new-value })
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-account (account-id uint))
  (map-get? financial-accounts { account-id: account-id })
)

(define-read-only (get-transaction (transaction-id uint))
  (map-get? transactions { transaction-id: transaction-id })
)

(define-read-only (get-deductible-expense (expense-id uint))
  (map-get? deductible-expenses { expense-id: expense-id })
)

(define-read-only (get-investment (investment-id uint))
  (map-get? investment-basis { investment-id: investment-id })
)

(define-read-only (get-user-accounts (user principal))
  (map-get? user-accounts { user: user })
)

(define-read-only (calculate-capital-gain (investment-id uint))
  (match (map-get? investment-basis { investment-id: investment-id })
    investment
      (ok (if (> (get current-value investment) (get purchase-price investment))
            (- (get current-value investment) (get purchase-price investment))
            u0))
    err-not-found
  )
)

(define-read-only (get-account-nonce)
  (ok (var-get account-nonce))
)

(define-read-only (get-transaction-nonce)
  (ok (var-get transaction-nonce))
)


;; title: financial-data-aggregator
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

