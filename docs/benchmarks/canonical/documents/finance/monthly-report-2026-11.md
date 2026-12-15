# Monthly Finance Report — November 2026
Date: 2026-11-30
Owner: Ritu Sen (with Ananya Rao)
Currency: INR (amounts shown in rupees; database stores integer paise)

## Headline
- Active transactions (view active_transactions): 118.
- Soft-deleted transactions excluded from this report: 6.
- Income: **₹1,10,500.00** across 3 income entries.
- Expense: **₹1,15,371.00**.
- Net balance: **-₹4,871.00**.
- Rent: ₹28,500.00; Food: ₹25,550.00; Subscriptions: ₹2,981.00.

## Expense by category
| Category | Active count | Total | Share | Vs budget |
| --- | --- | --- | --- | --- |
| Rent | 1 | ₹28,500.00 | 24.7% | ₹0.00 |
| Food | 51 | ₹25,550.00 | 22.1% | ₹3,850.00 |
| Groceries | 9 | ₹12,770.00 | 11.1% | -₹1,230.00 |
| Shopping | 3 | ₹7,597.00 | 6.6% | ₹1,497.00 |
| Entertainment | 6 | ₹7,500.00 | 6.5% | -₹1,500.00 |
| Travel | 3 | ₹6,690.00 | 5.8% | ₹1,690.00 |
| Utilities | 5 | ₹5,983.00 | 5.2% | -₹917.00 |
| Transport | 23 | ₹5,570.00 | 4.8% | ₹570.00 |
| Health | 3 | ₹4,780.00 | 4.1% | -₹220.00 |
| Gifts | 2 | ₹4,000.00 | 3.5% | -₹1,000.00 |
| Education | 1 | ₹3,200.00 | 2.8% | ₹300.00 |
| Subscriptions | 7 | ₹2,981.00 | 2.6% | -₹19.00 |
| (uncategorized) | 1 | ₹250.00 | 0.2% | ₹50.00 |

## Income by category
| Category | Count | Total |
| --- | --- | --- |
| Salary | 1 | ₹85,000.00 |
| Freelance | 2 | ₹25,500.00 |

## Payment methods (active)
| Method | Count | Expense | Income |
| --- | --- | --- | --- |
| card | 48 | ₹46,257.00 | ₹0.00 |
| cash | 25 | ₹8,340.00 | ₹0.00 |
| upi | 23 | ₹14,465.00 | ₹0.00 |
| online | 20 | ₹45,059.00 | ₹1,10,500.00 |
| other | 1 | ₹1,000.00 | ₹0.00 |
| unspecified | 1 | ₹250.00 | ₹0.00 |

## Five largest active expenses
| ID | Date | Category | Description | Person / place | Method | Amount |
| --- | --- | --- | --- | --- | --- | --- |
| txn_202611_001 | 2026-11-01 | Rent | November apartment rent | Rao Properties / Indiranagar | online | ₹28,500.00 |
| txn_202611_102 | 2026-11-25 | Travel | Mysuru hotel advance | MakeMyTrip | online | ₹4,200.00 |
| txn_202611_081 | 2026-11-20 | Shopping | Noise-cancelling headphones | Amazon | card | ₹3,499.00 |
| txn_202611_034 | 2026-11-09 | Education | Restored after payment confirmation — Coursera SQL course | Coursera | online | ₹3,200.00 |
| txn_202611_027 | 2026-11-07 | Groceries | Weekly groceries and cleaning supplies | Spencer's | card | ₹3,150.00 |

## Top expense tags
| Tag | Count | Total |
| --- | --- | --- |
| fixed | 1 | ₹28,500.00 |
| housing | 1 | ₹28,500.00 |
| weekly-essentials | 9 | ₹12,770.00 |
| eating-out | 12 | ₹11,190.00 |
| monthly | 12 | ₹10,865.00 |
| friends | 5 | ₹9,200.00 |

## Reconciliation notes
- November salary (₹85,000.00) posted on 2026-11-30; freelance invoices NL-1101 and KD-118 added ₹25,500.00.
- Six soft-deleted rows in November were excluded (duplicate Swiggy/Uber, wrong grocery amount, test entry, duplicate gym, cancelled hotel).
- The Coursera SQL course (₹3,200.00) was restored after payment confirmation and is active with the restored tag.
- Food and Shopping finished over plan; Groceries and Utilities finished under plan.
- Netflix was charged ₹649.00 on 2026-11-07; cancellation was requested before December renewal (see subscriptions audit).

Source of truth: SQLite table transactions filtered with deleted_at IS NULL (equivalent to the active_transactions view).
