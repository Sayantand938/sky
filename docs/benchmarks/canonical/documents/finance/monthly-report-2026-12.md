# Monthly Finance Report — December 2026
Date: 2026-12-31
Owner: Ritu Sen (with Ananya Rao)
Currency: INR (amounts shown in rupees; database stores integer paise)

## Headline
- Active transactions (view active_transactions): 140.
- Soft-deleted transactions excluded from this report: 6.
- Income: **₹1,28,790.00** across 6 income entries.
- Expense: **₹1,44,016.00**.
- Net balance: **-₹15,226.00**.
- Rent: ₹29,000.00; Food: ₹32,290.00; Subscriptions: ₹3,582.00.

## Expense by category
| Category | Active count | Total | Share | Vs budget |
| --- | --- | --- | --- | --- |
| Food | 59 | ₹32,290.00 | 22.4% | -₹3,210.00 |
| Rent | 1 | ₹29,000.00 | 20.1% | ₹0.00 |
| Travel | 4 | ₹14,150.00 | 9.8% | -₹2,850.00 |
| Shopping | 5 | ₹13,597.00 | 9.4% | -₹2,003.00 |
| Groceries | 8 | ₹11,710.00 | 8.1% | ₹610.00 |
| Gifts | 6 | ₹9,950.00 | 6.9% | ₹950.00 |
| Entertainment | 7 | ₹8,260.00 | 5.7% | ₹1,260.00 |
| Transport | 26 | ₹6,405.00 | 4.4% | -₹295.00 |
| Utilities | 5 | ₹6,333.00 | 4.4% | ₹33.00 |
| Health | 3 | ₹4,940.00 | 3.4% | -₹460.00 |
| Education | 2 | ₹3,649.00 | 2.5% | -₹151.00 |
| Subscriptions | 7 | ₹3,582.00 | 2.5% | -₹18.00 |
| (uncategorized) | 1 | ₹150.00 | 0.1% | -₹50.00 |

## Income by category
| Category | Count | Total |
| --- | --- | --- |
| Salary | 1 | ₹88,000.00 |
| Freelance | 3 | ₹35,500.00 |
| Reimbursement | 2 | ₹5,290.00 |

## Payment methods (active)
| Method | Count | Expense | Income |
| --- | --- | --- | --- |
| card | 60 | ₹69,207.00 | ₹0.00 |
| upi | 33 | ₹17,670.00 | ₹4,500.00 |
| cash | 23 | ₹12,250.00 | ₹0.00 |
| online | 23 | ₹44,739.00 | ₹1,24,290.00 |
| unspecified | 1 | ₹150.00 | ₹0.00 |

## Five largest active expenses
| ID | Date | Category | Description | Person / place | Method | Amount |
| --- | --- | --- | --- | --- | --- | --- |
| txn_202612_001 | 2026-12-01 | Rent | December apartment rent (revised) | Rao Properties / Indiranagar | online | ₹29,000.00 |
| txn_202612_029 | 2026-12-06 | Travel | Flight ticket for family visit | IndiGo / Bengaluru to Kochi | online | ₹5,400.00 |
| txn_202612_060 | 2026-12-13 | Travel | Hotel stay in Kochi | Zostel Kochi | card | ₹4,800.00 |
| txn_202612_121 | 2026-12-26 | Shopping | Tablet cover and accessories | Flipkart | card | ₹4,299.00 |
| txn_202612_113 | 2026-12-24 | Gifts | Christmas gifts for family | Family / Hamleys | card | ₹3,600.00 |

## Top expense tags
| Tag | Count | Total |
| --- | --- | --- |
| fixed | 1 | ₹29,000.00 |
| housing | 1 | ₹29,000.00 |
| rent-increase | 1 | ₹29,000.00 |
| family | 11 | ₹27,590.00 |
| travel | 5 | ₹15,500.00 |
| weekly-essentials | 8 | ₹11,710.00 |

## Reconciliation notes
- December salary (₹88,000.00) posted on 2026-12-31; freelance income reached ₹35,500.00, plus ₹5,290.00 in reimbursements (RE-01–RE-03).
- Six soft-deleted December rows were excluded, including the duplicate Netflix log and returned gift.
- Total expense changed by ₹28,645.00 (+24.8%) versus November; rent increased by ₹500.00.
- Subscriptions actual was ₹3,582.00 versus a planned ₹2,933.00. Netflix still billed ₹649.00 on 2026-12-07 despite the cancellation note — tracked as A-112.
- Christmas Day expenses include lunch at Taj West End and a movie outing; New Year party contribution and late snack are dated 2026-12-31.
- Reimbursement RE-04 (₹1,150.00) was still outstanding at month end.

Source of truth: SQLite table transactions filtered with deleted_at IS NULL (equivalent to the active_transactions view).
