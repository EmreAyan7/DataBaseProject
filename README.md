# Group02 - Hotel Chain Reservation System (CSE 301, Part 2)

Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
Emirhan Coban 230610001, Kardelen Bayraktar 230610053

## Requirements
PHP 8.1 or newer with the mysqli extension, MariaDB (tested on 10.11.14). XAMPP with PHP 8.2 should work.

## Setup
1. Import the two SQL files in this order (both can be re-run; the first one resets the database):

       mysql -u root -p --default-character-set=utf8mb4 < sql/Group02_Part1_HotelChainDB.sql
       mysql -u root -p --default-character-set=utf8mb4 < sql/Group02_Part2_Procedures_Triggers.sql

2. XAMPP: copy the `app` folder to `htdocs/hotel` and open http://localhost/hotel/login.php
   Without XAMPP: `cd app && php -S localhost:8000` and open http://localhost:8000/login.php
3. Database user and password are read in `app/includes/config.php` (default: root, empty password).

## Demo accounts (password for all sample accounts: Demo@2026)
| Role | Account type on the login page | User name |
|---|---|---|
| Guest | Guest | mehmetkorkmaz1 |
| Receptionist (hotel 1) | Staff | emma.brown1 |
| Receptionist (hotel 76) | Staff | olga.tas302 |
| Admin | Staff | anna.simsek4 |

## Demonstration order used in the report
1. Guest mehmetkorkmaz1: Search rooms (hotel Harbor Grand Istanbul, check-in today, 3 nights), Book, order a service.
2. Receptionist emma.brown1: open that reservation, record a payment, Check in.
3. Receptionist olga.tas302: open reservation 826, Check out (refused), record the balance, Check out.
4. Guest liamozturk95: open reservation 826, submit a review.
5. Admin anna.simsek4: Reports, Administration.

`php benchmark.php` (next to this file) reproduces the data-traffic measurements.
If you copy only `app` to htdocs, run the benchmark from the unzipped project folder.
