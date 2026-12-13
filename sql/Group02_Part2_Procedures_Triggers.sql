-- ============================================================
-- CSE 301 Database Management - Fall 2026
-- Project Part 2: Stored procedures and triggers
-- Group ID : Group02 - Hotel Chain Reservation System
-- Members  : Emre Ayan          - 230610049
--            Duha Tutal         - 230610012
--            Kerem Bilginer     - 230610014
--            Emirhan Coban      - 230610001
--            Kardelen Bayraktar - 230610053
-- Run AFTER the Part 1 file:
--   mysql -u root -p --default-character-set=utf8mb4 < Group02_Part2_Procedures_Triggers.sql
-- ============================================================
SET NAMES utf8mb4;
USE hotel_chain_db;
DELIMITER $$

-- ==================== 1. TRIGGERS ============================

DROP TRIGGER IF EXISTS trg_rr_before_insert $$
CREATE TRIGGER trg_rr_before_insert BEFORE INSERT ON Reservation_Room
FOR EACH ROW
BEGIN
    DECLARE v_in, v_out DATE;
    DECLARE v_status, v_room_status VARCHAR(20);
    DECLARE v_hotel INT;
    SELECT check_in, check_out, status INTO v_in, v_out, v_status
      FROM Reservation WHERE reservation_id = NEW.reservation_id;
    SELECT status, hotel_id INTO v_room_status, v_hotel FROM Room WHERE room_id = NEW.room_id;
    IF v_status <> 'confirmed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Rooms can be added only to a confirmed reservation';
    END IF;
    IF v_room_status = 'maintenance' OR (v_room_status = 'occupied' AND v_in <= CURDATE()) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Room is not available';
    END IF;
    IF EXISTS (SELECT 1 FROM Reservation_Room rr JOIN Room rm ON rm.room_id = rr.room_id
                WHERE rr.reservation_id = NEW.reservation_id AND rm.hotel_id <> v_hotel) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'All rooms of a reservation must be in the same hotel';
    END IF;
    IF EXISTS (SELECT 1 FROM Reservation_Room rr
                 JOIN Reservation r ON r.reservation_id = rr.reservation_id
                WHERE rr.room_id = NEW.room_id AND r.reservation_id <> NEW.reservation_id
                  AND r.status <> 'cancelled' AND r.check_in < v_out AND r.check_out > v_in) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Room is already booked for these dates';
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_rr_after_insert $$
CREATE TRIGGER trg_rr_after_insert AFTER INSERT ON Reservation_Room
FOR EACH ROW
    UPDATE Reservation
       SET total_amount = total_amount + DATEDIFF(check_out, check_in) *
           (SELECT t.base_price FROM Room rm JOIN RoomType t ON t.type_id = rm.type_id
             WHERE rm.room_id = NEW.room_id)
     WHERE reservation_id = NEW.reservation_id $$

DROP TRIGGER IF EXISTS trg_rr_after_delete $$
CREATE TRIGGER trg_rr_after_delete AFTER DELETE ON Reservation_Room
FOR EACH ROW
    UPDATE Reservation
       SET total_amount = total_amount - DATEDIFF(check_out, check_in) *
           (SELECT t.base_price FROM Room rm JOIN RoomType t ON t.type_id = rm.type_id
             WHERE rm.room_id = OLD.room_id)
     WHERE reservation_id = OLD.reservation_id $$

DROP TRIGGER IF EXISTS trg_rs_before_insert $$
CREATE TRIGGER trg_rs_before_insert BEFORE INSERT ON Reservation_Service
FOR EACH ROW
BEGIN
    DECLARE v_in, v_out DATE;
    DECLARE v_status VARCHAR(20);
    SELECT check_in, check_out, status INTO v_in, v_out, v_status
      FROM Reservation WHERE reservation_id = NEW.reservation_id;
    IF v_status NOT IN ('confirmed', 'checked_in') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Services can be ordered only for an open reservation';
    END IF;
    IF NEW.order_date < v_in OR NEW.order_date > v_out THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order date must lie within the stay';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM Service s
                     JOIN Room rm ON rm.hotel_id = s.hotel_id
                     JOIN Reservation_Room rr ON rr.room_id = rm.room_id
                    WHERE s.service_id = NEW.service_id AND rr.reservation_id = NEW.reservation_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Service does not belong to the hotel of the reservation';
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_rs_after_insert $$
CREATE TRIGGER trg_rs_after_insert AFTER INSERT ON Reservation_Service
FOR EACH ROW
    UPDATE Reservation
       SET total_amount = total_amount + NEW.quantity *
           (SELECT price FROM Service WHERE service_id = NEW.service_id)
     WHERE reservation_id = NEW.reservation_id $$

DROP TRIGGER IF EXISTS trg_rs_after_update $$
CREATE TRIGGER trg_rs_after_update AFTER UPDATE ON Reservation_Service
FOR EACH ROW
    UPDATE Reservation
       SET total_amount = total_amount + (NEW.quantity - OLD.quantity) *
           (SELECT price FROM Service WHERE service_id = NEW.service_id)
     WHERE reservation_id = NEW.reservation_id $$

DROP TRIGGER IF EXISTS trg_payment_before_insert $$
CREATE TRIGGER trg_payment_before_insert BEFORE INSERT ON Payment
FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE v_total, v_paid DECIMAL(10,2);
    SELECT status, total_amount INTO v_status, v_total
      FROM Reservation WHERE reservation_id = NEW.reservation_id;
    SELECT COALESCE(SUM(amount), 0) INTO v_paid FROM Payment WHERE reservation_id = NEW.reservation_id;
    IF v_status = 'cancelled' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A cancelled reservation cannot be paid';
    END IF;
    IF v_paid + NEW.amount > v_total THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment exceeds the remaining balance';
    END IF;
    IF NEW.payment_date > CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment date cannot be in the future';
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_reservation_before_update $$
CREATE TRIGGER trg_reservation_before_update BEFORE UPDATE ON Reservation
FOR EACH ROW
BEGIN
    DECLARE v_night_price DECIMAL(10,2);
    DECLARE v_paid DECIMAL(10,2);
    IF NEW.status <> OLD.status THEN
        IF NOT ((OLD.status = 'confirmed'  AND NEW.status IN ('checked_in', 'cancelled')) OR
                (OLD.status = 'checked_in' AND NEW.status = 'completed')) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This status change is not allowed';
        END IF;
        IF NEW.status = 'checked_in' THEN
            IF CURDATE() < NEW.check_in OR CURDATE() >= NEW.check_out THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Check-in is possible only during the reserved dates';
            END IF;
            IF EXISTS (SELECT 1 FROM Reservation_Room rr JOIN Room rm ON rm.room_id = rr.room_id
                        WHERE rr.reservation_id = NEW.reservation_id AND rm.status <> 'available') THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A reserved room is not available yet';
            END IF;
        END IF;
        IF NEW.status = 'completed' THEN
            SELECT COALESCE(SUM(amount), 0) INTO v_paid FROM Payment WHERE reservation_id = NEW.reservation_id;
            IF v_paid < NEW.total_amount THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Check-out refused: the balance is not fully paid';
            END IF;
        END IF;
    END IF;
    IF NEW.staff_id IS NOT NULL AND NOT (NEW.staff_id <=> OLD.staff_id) THEN
        IF EXISTS (SELECT 1 FROM Reservation_Room rr JOIN Room rm ON rm.room_id = rr.room_id
                    WHERE rr.reservation_id = NEW.reservation_id AND rm.hotel_id <>
                          (SELECT d.hotel_id FROM Staff s JOIN Department d ON d.dept_id = s.dept_id
                            WHERE s.staff_id = NEW.staff_id)) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Staff can handle reservations of their own hotel only';
        END IF;
    END IF;
    IF NEW.check_in <> OLD.check_in OR NEW.check_out <> OLD.check_out THEN
        IF OLD.status <> 'confirmed' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a confirmed reservation can change its dates';
        END IF;
        IF EXISTS (SELECT 1 FROM Reservation_Room mine
                     JOIN Reservation_Room other ON other.room_id = mine.room_id
                                               AND other.reservation_id <> mine.reservation_id
                     JOIN Reservation r ON r.reservation_id = other.reservation_id
                    WHERE mine.reservation_id = NEW.reservation_id AND r.status <> 'cancelled'
                      AND r.check_in < NEW.check_out AND r.check_out > NEW.check_in) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Room is already booked for the new dates';
        END IF;
        IF EXISTS (SELECT 1 FROM Reservation_Service WHERE reservation_id = NEW.reservation_id
                      AND (order_date < NEW.check_in OR order_date > NEW.check_out)) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A service order would fall outside the new stay';
        END IF;
        SELECT COALESCE(SUM(t.base_price), 0) INTO v_night_price
          FROM Reservation_Room rr JOIN Room rm ON rm.room_id = rr.room_id
          JOIN RoomType t ON t.type_id = rm.type_id
         WHERE rr.reservation_id = NEW.reservation_id;
        SET NEW.total_amount = OLD.total_amount
            + (DATEDIFF(NEW.check_out, NEW.check_in) - DATEDIFF(OLD.check_out, OLD.check_in)) * v_night_price;
        SELECT COALESCE(SUM(amount), 0) INTO v_paid FROM Payment WHERE reservation_id = NEW.reservation_id;
        IF v_paid > NEW.total_amount THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'New total would be lower than the amount already paid';
        END IF;
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_reservation_after_update $$
CREATE TRIGGER trg_reservation_after_update AFTER UPDATE ON Reservation
FOR EACH ROW
BEGIN
    IF NEW.status = 'checked_in' AND OLD.status <> 'checked_in' THEN
        UPDATE Room SET status = 'occupied'
         WHERE room_id IN (SELECT room_id FROM Reservation_Room WHERE reservation_id = NEW.reservation_id);
    END IF;
    IF NEW.status = 'completed' AND OLD.status = 'checked_in' THEN
        UPDATE Room SET status = 'available'
         WHERE room_id IN (SELECT room_id FROM Reservation_Room WHERE reservation_id = NEW.reservation_id);
    END IF;
END $$

DROP TRIGGER IF EXISTS trg_review_before_insert $$
CREATE TRIGGER trg_review_before_insert BEFORE INSERT ON Review
FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE v_out DATE;
    SELECT status, check_out INTO v_status, v_out FROM Reservation WHERE reservation_id = NEW.reservation_id;
    IF v_status <> 'completed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a completed stay can be reviewed';
    END IF;
    IF NEW.review_date < v_out OR NEW.review_date > CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A review can be written from the check-out date on';
    END IF;
END $$

-- ==================== 2. AUTHENTICATION ======================

DROP PROCEDURE IF EXISTS sp_staff_login $$
CREATE PROCEDURE sp_staff_login(IN p_username VARCHAR(50))
    SELECT s.staff_id, s.first_name, s.last_name, s.role, s.password_hash, h.hotel_id, h.name AS hotel_name
      FROM Staff s
      JOIN Department d ON d.dept_id = s.dept_id
      JOIN Hotel h ON h.hotel_id = d.hotel_id
     WHERE s.username = p_username $$

DROP PROCEDURE IF EXISTS sp_guest_login $$
CREATE PROCEDURE sp_guest_login(IN p_username VARCHAR(50))
    SELECT guest_id, first_name, last_name, password_hash FROM Guest WHERE username = p_username $$

DROP PROCEDURE IF EXISTS sp_guest_register $$
CREATE PROCEDURE sp_guest_register(IN p_first VARCHAR(50), IN p_last VARCHAR(50), IN p_email VARCHAR(100),
    IN p_phone VARCHAR(20), IN p_nat VARCHAR(40), IN p_username VARCHAR(50), IN p_hash VARCHAR(255))
    INSERT INTO Guest (first_name, last_name, email, phone, nationality, username, password_hash)
    VALUES (p_first, p_last, p_email, p_phone, p_nat, p_username, p_hash) $$

-- ==================== 3. SEARCH AND RESERVATIONS =============

DROP PROCEDURE IF EXISTS sp_hotel_options $$
CREATE PROCEDURE sp_hotel_options()
    SELECT hotel_id, name, city FROM Hotel ORDER BY name $$

DROP PROCEDURE IF EXISTS sp_search_rooms $$
CREATE PROCEDURE sp_search_rooms(IN p_hotel INT, IN p_in DATE, IN p_out DATE, IN p_guests INT)
    SELECT rm.room_id, rm.room_number, rm.`floor`, t.type_name, t.capacity, t.base_price,
           DATEDIFF(p_out, p_in) * t.base_price AS stay_price,
           GROUP_CONCAT(a.amenity_name ORDER BY a.amenity_name SEPARATOR ', ') AS amenities
      FROM Room rm
      JOIN Hotel h ON h.hotel_id = rm.hotel_id
      JOIN RoomType t ON t.type_id = rm.type_id
      LEFT JOIN RoomType_Amenity ta ON ta.type_id = t.type_id
      LEFT JOIN Amenity a ON a.amenity_id = ta.amenity_id
     WHERE h.hotel_id = p_hotel AND t.capacity >= p_guests AND rm.status <> 'maintenance'
       AND NOT (rm.status = 'occupied' AND p_in <= CURDATE())
       AND NOT EXISTS (SELECT 1 FROM Reservation_Room rr
                         JOIN Reservation r ON r.reservation_id = rr.reservation_id
                        WHERE rr.room_id = rm.room_id AND r.status <> 'cancelled'
                          AND r.check_in < p_out AND r.check_out > p_in)
     GROUP BY rm.room_id, rm.room_number, rm.`floor`, t.type_name, t.capacity, t.base_price
     ORDER BY t.base_price, rm.room_number $$

DROP PROCEDURE IF EXISTS sp_guest_find $$
CREATE PROCEDURE sp_guest_find(IN p_term VARCHAR(100))
    SELECT guest_id, first_name, last_name, username, email FROM Guest
     WHERE username = p_term OR email = p_term $$

DROP PROCEDURE IF EXISTS sp_reservation_create $$
CREATE PROCEDURE sp_reservation_create(IN p_guest INT, IN p_staff INT, IN p_room INT, IN p_in DATE, IN p_out DATE)
BEGIN
    DECLARE v_id, v_room INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    IF p_in < CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Check-in date cannot be in the past';
    END IF;
    IF p_staff IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM Staff s JOIN Department d ON d.dept_id = s.dept_id
          JOIN Room rm ON rm.hotel_id = d.hotel_id
         WHERE s.staff_id = p_staff AND rm.room_id = p_room) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Staff can book rooms of their own hotel only';
    END IF;
    START TRANSACTION;
    -- lock the room row so that two users cannot book it at the same moment
    SELECT room_id INTO v_room FROM Room WHERE room_id = p_room FOR UPDATE;
    INSERT INTO Reservation (check_in, check_out, status, total_amount, guest_id, staff_id)
    VALUES (p_in, p_out, 'confirmed', 0, p_guest, p_staff);
    SET v_id = LAST_INSERT_ID();
    INSERT INTO Reservation_Room (reservation_id, room_id) VALUES (v_id, p_room);
    COMMIT;
    SELECT v_id AS reservation_id;
END $$

DROP PROCEDURE IF EXISTS sp_reservation_add_room $$
CREATE PROCEDURE sp_reservation_add_room(IN p_res INT, IN p_room INT)
    INSERT INTO Reservation_Room (reservation_id, room_id) VALUES (p_res, p_room) $$

DROP PROCEDURE IF EXISTS sp_reservation_remove_room $$
CREATE PROCEDURE sp_reservation_remove_room(IN p_res INT, IN p_room INT)
BEGIN
    IF (SELECT COUNT(*) FROM Reservation_Room WHERE reservation_id = p_res) <= 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A reservation needs at least one room';
    END IF;
    IF (SELECT status FROM Reservation WHERE reservation_id = p_res) <> 'confirmed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Rooms can be removed only from a confirmed reservation';
    END IF;
    IF (SELECT r.total_amount - DATEDIFF(r.check_out, r.check_in) * t.base_price
          FROM Reservation r JOIN Room rm ON rm.room_id = p_room
          JOIN RoomType t ON t.type_id = rm.type_id WHERE r.reservation_id = p_res)
       < (SELECT COALESCE(SUM(amount), 0) FROM Payment WHERE reservation_id = p_res) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'New total would be lower than the amount already paid';
    END IF;
    DELETE FROM Reservation_Room WHERE reservation_id = p_res AND room_id = p_room;
END $$

DROP PROCEDURE IF EXISTS sp_reservation_change_dates $$
CREATE PROCEDURE sp_reservation_change_dates(IN p_res INT, IN p_in DATE, IN p_out DATE)
BEGIN
    IF p_in < CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Check-in date cannot be in the past';
    END IF;
    UPDATE Reservation SET check_in = p_in, check_out = p_out WHERE reservation_id = p_res;
END $$

DROP PROCEDURE IF EXISTS sp_reservation_cancel $$
CREATE PROCEDURE sp_reservation_cancel(IN p_res INT)
    UPDATE Reservation SET status = 'cancelled' WHERE reservation_id = p_res $$

DROP PROCEDURE IF EXISTS sp_reservation_checkin $$
CREATE PROCEDURE sp_reservation_checkin(IN p_res INT, IN p_staff INT)
    UPDATE Reservation SET status = 'checked_in', staff_id = p_staff WHERE reservation_id = p_res $$

DROP PROCEDURE IF EXISTS sp_reservation_checkout $$
CREATE PROCEDURE sp_reservation_checkout(IN p_res INT, IN p_staff INT)
    UPDATE Reservation SET status = 'completed', staff_id = p_staff WHERE reservation_id = p_res $$

DROP PROCEDURE IF EXISTS sp_reservation_list $$
CREATE PROCEDURE sp_reservation_list(IN p_guest INT, IN p_hotel INT, IN p_status VARCHAR(20),
                                     IN p_limit INT, IN p_offset INT)
    SELECT r.reservation_id, r.check_in, r.check_out, r.status, r.total_amount,
           CONCAT(g.first_name, ' ', g.last_name) AS guest_name, h.name AS hotel_name,
           GROUP_CONCAT(rm.room_number ORDER BY rm.room_number SEPARATOR ', ') AS rooms
      FROM Reservation r
      JOIN Guest g ON g.guest_id = r.guest_id
      JOIN Reservation_Room rr ON rr.reservation_id = r.reservation_id
      JOIN Room rm ON rm.room_id = rr.room_id
      JOIN Hotel h ON h.hotel_id = rm.hotel_id
     WHERE (p_guest IS NULL OR r.guest_id = p_guest)
       AND (p_hotel IS NULL OR h.hotel_id = p_hotel)
       AND (p_status IS NULL OR r.status = p_status)
     GROUP BY r.reservation_id, r.check_in, r.check_out, r.status, r.total_amount,
              g.first_name, g.last_name, h.name
     ORDER BY r.reservation_id DESC
     LIMIT p_limit OFFSET p_offset $$

-- Returns no row when the reservation is outside the caller's scope (guest or hotel).
DROP PROCEDURE IF EXISTS sp_reservation_detail $$
CREATE PROCEDURE sp_reservation_detail(IN p_res INT, IN p_guest INT, IN p_hotel INT)
    SELECT r.reservation_id, r.check_in, r.check_out, r.status, r.total_amount, r.guest_id,
           CONCAT(g.first_name, ' ', g.last_name) AS guest_name, g.email,
           h.hotel_id, h.name AS hotel_name,
           CONCAT(s.first_name, ' ', s.last_name) AS handled_by,
           COALESCE((SELECT SUM(amount) FROM Payment p WHERE p.reservation_id = r.reservation_id), 0) AS paid,
           (SELECT COUNT(*) FROM Review v WHERE v.reservation_id = r.reservation_id) AS reviewed
      FROM Reservation r
      JOIN Guest g ON g.guest_id = r.guest_id
      JOIN Reservation_Room rr ON rr.reservation_id = r.reservation_id
      JOIN Room rm ON rm.room_id = rr.room_id
      JOIN Hotel h ON h.hotel_id = rm.hotel_id
      LEFT JOIN Staff s ON s.staff_id = r.staff_id
     WHERE r.reservation_id = p_res
       AND (p_guest IS NULL OR r.guest_id = p_guest)
       AND (p_hotel IS NULL OR h.hotel_id = p_hotel)
     LIMIT 1 $$

DROP PROCEDURE IF EXISTS sp_reservation_rooms $$
CREATE PROCEDURE sp_reservation_rooms(IN p_res INT)
    SELECT rm.room_id, rm.room_number, rm.status, t.type_name, t.base_price
      FROM Reservation_Room rr
      JOIN Room rm ON rm.room_id = rr.room_id
      JOIN RoomType t ON t.type_id = rm.type_id
     WHERE rr.reservation_id = p_res
     ORDER BY rm.room_number $$

-- ==================== 4. SERVICES, PAYMENTS, REVIEWS =========

DROP PROCEDURE IF EXISTS sp_hotel_services $$
CREATE PROCEDURE sp_hotel_services(IN p_hotel INT)
    SELECT service_id, service_name, price FROM Service WHERE hotel_id = p_hotel ORDER BY service_name $$

DROP PROCEDURE IF EXISTS sp_service_order $$
CREATE PROCEDURE sp_service_order(IN p_res INT, IN p_service INT, IN p_qty INT, IN p_date DATE)
BEGIN
    IF EXISTS (SELECT 1 FROM Reservation_Service WHERE reservation_id = p_res AND service_id = p_service) THEN
        IF (SELECT status FROM Reservation WHERE reservation_id = p_res) NOT IN ('confirmed', 'checked_in') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Services can be ordered only for an open reservation';
        END IF;
        IF p_qty <= 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity must be positive';
        END IF;
        UPDATE Reservation_Service SET quantity = quantity + p_qty
         WHERE reservation_id = p_res AND service_id = p_service;
    ELSE
        INSERT INTO Reservation_Service (reservation_id, service_id, quantity, order_date)
        VALUES (p_res, p_service, p_qty, p_date);
    END IF;
END $$

DROP PROCEDURE IF EXISTS sp_reservation_services $$
CREATE PROCEDURE sp_reservation_services(IN p_res INT)
    SELECT s.service_name, h.name AS hotel_name, s.price, x.quantity, s.price * x.quantity AS line_total,
           x.order_date
      FROM Reservation_Service x
      JOIN Service s ON s.service_id = x.service_id
      JOIN Hotel h ON h.hotel_id = s.hotel_id
     WHERE x.reservation_id = p_res
     ORDER BY x.order_date, s.service_name $$

DROP PROCEDURE IF EXISTS sp_payment_record $$
CREATE PROCEDURE sp_payment_record(IN p_res INT, IN p_amount DECIMAL(10,2), IN p_method VARCHAR(20))
    INSERT INTO Payment (amount, method, payment_date, reservation_id)
    VALUES (p_amount, p_method, CURDATE(), p_res) $$

DROP PROCEDURE IF EXISTS sp_reservation_payments $$
CREATE PROCEDURE sp_reservation_payments(IN p_res INT)
    SELECT payment_id, amount, method, payment_date FROM Payment
     WHERE reservation_id = p_res ORDER BY payment_id $$

DROP PROCEDURE IF EXISTS sp_review_submit $$
CREATE PROCEDURE sp_review_submit(IN p_res INT, IN p_rating INT, IN p_comment VARCHAR(500))
    INSERT INTO Review (rating, `comment`, review_date, reservation_id)
    VALUES (p_rating, NULLIF(p_comment, ''), CURDATE(), p_res) $$

DROP PROCEDURE IF EXISTS sp_hotel_reviews $$
CREATE PROCEDURE sp_hotel_reviews(IN p_hotel INT, IN p_limit INT, IN p_offset INT)
    SELECT v.review_date, v.rating, v.`comment`, g.first_name, h.name AS hotel_name,
           GROUP_CONCAT(rm.room_number ORDER BY rm.room_number SEPARATOR ', ') AS rooms
      FROM Review v
      JOIN Reservation r ON r.reservation_id = v.reservation_id
      JOIN Guest g ON g.guest_id = r.guest_id
      JOIN Reservation_Room rr ON rr.reservation_id = r.reservation_id
      JOIN Room rm ON rm.room_id = rr.room_id
      JOIN Hotel h ON h.hotel_id = rm.hotel_id
     WHERE h.hotel_id = p_hotel
     GROUP BY v.review_id, v.review_date, v.rating, v.`comment`, g.first_name, h.name
     ORDER BY v.review_date DESC, v.review_id DESC
     LIMIT p_limit OFFSET p_offset $$

-- ==================== 5. REPORTS =============================

DROP PROCEDURE IF EXISTS sp_report_hotel_performance $$
CREATE PROCEDURE sp_report_hotel_performance(IN p_min_star INT, IN p_limit INT, IN p_offset INT)
    SELECT h.hotel_id, h.name AS hotel_name, h.city, h.star_rating,
           rc.total_rooms, rc.occupied_rooms,
           ROUND(100 * rc.occupied_rooms / rc.total_rooms, 1) AS occupancy_pct,
           COALESCE(st.reservations, 0) AS reservations,
           COALESCE(st.billed, 0) AS billed,
           COALESCE(st.collected, 0) AS collected,
           ROUND(st.avg_rating, 2) AS avg_rating,
           COALESCE(st.reviews, 0) AS reviews
      FROM Hotel h
      JOIN (SELECT hotel_id, COUNT(*) AS total_rooms, SUM(status = 'occupied') AS occupied_rooms
              FROM Room GROUP BY hotel_id) rc ON rc.hotel_id = h.hotel_id
      LEFT JOIN (SELECT rh.hotel_id, COUNT(*) AS reservations, SUM(r.total_amount) AS billed,
                        SUM(COALESCE(p.paid, 0)) AS collected,
                        AVG(v.rating) AS avg_rating, COUNT(v.review_id) AS reviews
                   FROM (SELECT DISTINCT rr.reservation_id, rm.hotel_id
                           FROM Reservation_Room rr JOIN Room rm ON rm.room_id = rr.room_id) rh
                   JOIN Reservation r ON r.reservation_id = rh.reservation_id AND r.status <> 'cancelled'
                   LEFT JOIN (SELECT reservation_id, SUM(amount) AS paid
                                FROM Payment GROUP BY reservation_id) p
                          ON p.reservation_id = r.reservation_id
                   LEFT JOIN Review v ON v.reservation_id = r.reservation_id
                  GROUP BY rh.hotel_id) st ON st.hotel_id = h.hotel_id
     WHERE h.star_rating >= p_min_star
     ORDER BY collected DESC, h.hotel_id
     LIMIT p_limit OFFSET p_offset $$

DROP PROCEDURE IF EXISTS sp_report_unpaid $$
CREATE PROCEDURE sp_report_unpaid(IN p_limit INT, IN p_offset INT)
    SELECT r.reservation_id, r.status, CONCAT(g.first_name, ' ', g.last_name) AS guest_name,
           h.name AS hotel_name, r.total_amount, COALESCE(p.paid, 0) AS paid,
           r.total_amount - COALESCE(p.paid, 0) AS balance
      FROM Reservation r
      JOIN Guest g ON g.guest_id = r.guest_id
      JOIN Reservation_Room rr ON rr.reservation_id = r.reservation_id
      JOIN Room rm ON rm.room_id = rr.room_id
      JOIN Hotel h ON h.hotel_id = rm.hotel_id
      LEFT JOIN (SELECT reservation_id, SUM(amount) AS paid FROM Payment GROUP BY reservation_id) p
             ON p.reservation_id = r.reservation_id
     WHERE r.status <> 'cancelled'
     GROUP BY r.reservation_id, r.status, g.first_name, g.last_name, h.name, r.total_amount, p.paid
    HAVING balance > 0
     ORDER BY balance DESC, r.reservation_id
     LIMIT p_limit OFFSET p_offset $$

DROP PROCEDURE IF EXISTS sp_report_service_sales $$
CREATE PROCEDURE sp_report_service_sales(IN p_limit INT)
    SELECT h.name AS hotel_name, s.service_name, COUNT(*) AS orders, SUM(x.quantity) AS units,
           SUM(x.quantity * s.price) AS revenue
      FROM Hotel h
      JOIN Service s ON s.hotel_id = h.hotel_id
      JOIN Reservation_Service x ON x.service_id = s.service_id
      JOIN Reservation r ON r.reservation_id = x.reservation_id
     WHERE r.status <> 'cancelled'
     GROUP BY h.hotel_id, h.name, s.service_id, s.service_name
     ORDER BY revenue DESC, s.service_id
     LIMIT p_limit $$

DROP PROCEDURE IF EXISTS sp_report_payments $$
CREATE PROCEDURE sp_report_payments(IN p_limit INT, IN p_offset INT)
    SELECT p.payment_id, p.payment_date, p.amount, p.method, r.reservation_id,
           CONCAT(g.first_name, ' ', g.last_name) AS guest_name
      FROM Payment p
      JOIN Reservation r ON r.reservation_id = p.reservation_id
      JOIN Guest g ON g.guest_id = r.guest_id
     ORDER BY p.payment_id DESC
     LIMIT p_limit OFFSET p_offset $$

-- ==================== 6. ADMINISTRATION (CRUD) ===============
-- *_save: p_id NULL inserts a new row, otherwise updates that row.

DROP PROCEDURE IF EXISTS sp_hotel_list $$
CREATE PROCEDURE sp_hotel_list(IN p_search VARCHAR(100), IN p_limit INT, IN p_offset INT)
    SELECT hotel_id, name, city, address, phone, star_rating FROM Hotel
     WHERE name LIKE CONCAT('%', p_search, '%') OR city LIKE CONCAT('%', p_search, '%')
     ORDER BY hotel_id DESC LIMIT p_limit OFFSET p_offset $$
DROP PROCEDURE IF EXISTS sp_hotel_save $$
CREATE PROCEDURE sp_hotel_save(IN p_id INT, IN p_name VARCHAR(100), IN p_city VARCHAR(60),
    IN p_address VARCHAR(150), IN p_phone VARCHAR(20), IN p_star INT)
BEGIN
    IF p_id IS NULL THEN
        INSERT INTO Hotel (name, city, address, phone, star_rating)
        VALUES (p_name, p_city, p_address, p_phone, p_star);
    ELSE
        UPDATE Hotel SET name = p_name, city = p_city, address = p_address, phone = p_phone,
               star_rating = p_star WHERE hotel_id = p_id;
    END IF;
END $$
DROP PROCEDURE IF EXISTS sp_hotel_delete $$
CREATE PROCEDURE sp_hotel_delete(IN p_id INT) DELETE FROM Hotel WHERE hotel_id = p_id $$

DROP PROCEDURE IF EXISTS sp_department_list $$
CREATE PROCEDURE sp_department_list(IN p_search VARCHAR(100), IN p_limit INT, IN p_offset INT)
    SELECT d.dept_id, d.dept_name, d.hotel_id, h.name AS hotel_name
      FROM Department d JOIN Hotel h ON h.hotel_id = d.hotel_id
     WHERE d.dept_name LIKE CONCAT('%', p_search, '%') OR h.name LIKE CONCAT('%', p_search, '%')
     ORDER BY d.dept_id DESC LIMIT p_limit OFFSET p_offset $$
DROP PROCEDURE IF EXISTS sp_department_save $$
CREATE PROCEDURE sp_department_save(IN p_id INT, IN p_name VARCHAR(60), IN p_hotel INT)
BEGIN
    IF p_id IS NULL THEN
        INSERT INTO Department (dept_name, hotel_id) VALUES (p_name, p_hotel);
    ELSE
        UPDATE Department SET dept_name = p_name, hotel_id = p_hotel WHERE dept_id = p_id;
    END IF;
END $$
DROP PROCEDURE IF EXISTS sp_department_delete $$
CREATE PROCEDURE sp_department_delete(IN p_id INT) DELETE FROM Department WHERE dept_id = p_id $$

DROP PROCEDURE IF EXISTS sp_staff_list $$
CREATE PROCEDURE sp_staff_list(IN p_search VARCHAR(100), IN p_limit INT, IN p_offset INT)
    SELECT s.staff_id, s.first_name, s.last_name, s.`position`, s.role, s.hire_date, s.salary,
           s.username, s.dept_id, d.dept_name, h.name AS hotel_name
      FROM Staff s
      JOIN Department d ON d.dept_id = s.dept_id
      JOIN Hotel h ON h.hotel_id = d.hotel_id
     WHERE s.username LIKE CONCAT('%', p_search, '%') OR s.last_name LIKE CONCAT('%', p_search, '%')
     ORDER BY s.staff_id DESC LIMIT p_limit OFFSET p_offset $$
DROP PROCEDURE IF EXISTS sp_staff_save $$
CREATE PROCEDURE sp_staff_save(IN p_id INT, IN p_first VARCHAR(50), IN p_last VARCHAR(50),
    IN p_position VARCHAR(60), IN p_role VARCHAR(20), IN p_hire DATE, IN p_salary DECIMAL(10,2),
    IN p_username VARCHAR(50), IN p_hash VARCHAR(255), IN p_dept INT)
BEGIN
    IF p_id IS NULL THEN
        IF p_hash IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A password is required for a new staff member';
        END IF;
        INSERT INTO Staff (first_name, last_name, `position`, role, hire_date, salary, username,
                           password_hash, dept_id)
        VALUES (p_first, p_last, p_position, p_role, p_hire, p_salary, p_username, p_hash, p_dept);
    ELSE
        UPDATE Staff SET first_name = p_first, last_name = p_last, `position` = p_position, role = p_role,
               hire_date = p_hire, salary = p_salary, username = p_username,
               password_hash = COALESCE(p_hash, password_hash), dept_id = p_dept
         WHERE staff_id = p_id;
    END IF;
END $$
DROP PROCEDURE IF EXISTS sp_staff_delete $$
CREATE PROCEDURE sp_staff_delete(IN p_id INT) DELETE FROM Staff WHERE staff_id = p_id $$

DROP PROCEDURE IF EXISTS sp_roomtype_list $$
CREATE PROCEDURE sp_roomtype_list(IN p_search VARCHAR(100), IN p_limit INT, IN p_offset INT)
    SELECT type_id, type_name, capacity, base_price FROM RoomType
     WHERE type_name LIKE CONCAT('%', p_search, '%')
     ORDER BY type_id DESC LIMIT p_limit OFFSET p_offset $$
DROP PROCEDURE IF EXISTS sp_roomtype_save $$
CREATE PROCEDURE sp_roomtype_save(IN p_id INT, IN p_name VARCHAR(60), IN p_capacity INT, IN p_price DECIMAL(8,2))
BEGIN
    IF p_id IS NULL THEN
        INSERT INTO RoomType (type_name, capacity, base_price) VALUES (p_name, p_capacity, p_price);
    ELSE
        UPDATE RoomType SET type_name = p_name, capacity = p_capacity, base_price = p_price WHERE type_id = p_id;
    END IF;
END $$
DROP PROCEDURE IF EXISTS sp_roomtype_delete $$
CREATE PROCEDURE sp_roomtype_delete(IN p_id INT) DELETE FROM RoomType WHERE type_id = p_id $$

DROP PROCEDURE IF EXISTS sp_room_list $$
CREATE PROCEDURE sp_room_list(IN p_search VARCHAR(100), IN p_limit INT, IN p_offset INT)
    SELECT rm.room_id, rm.room_number, rm.`floor`, rm.status, rm.hotel_id, rm.type_id,
           h.name AS hotel_name, t.type_name
      FROM Room rm
      JOIN Hotel h ON h.hotel_id = rm.hotel_id
      JOIN RoomType t ON t.type_id = rm.type_id
     WHERE h.name LIKE CONCAT('%', p_search, '%') OR rm.room_number = p_search
     ORDER BY rm.room_id DESC LIMIT p_limit OFFSET p_offset $$
DROP PROCEDURE IF EXISTS sp_room_save $$
CREATE PROCEDURE sp_room_save(IN p_id INT, IN p_number VARCHAR(10), IN p_floor INT, IN p_status VARCHAR(20),
    IN p_hotel INT, IN p_type INT)
BEGIN
    IF p_id IS NULL THEN
        INSERT INTO Room (room_number, `floor`, status, hotel_id, type_id)
        VALUES (p_number, p_floor, p_status, p_hotel, p_type);
    ELSE
        -- 'occupied' is set and cleared only by check-in / check-out (trigger)
        UPDATE Room SET room_number = p_number, `floor` = p_floor,
               status = IF(status = 'occupied', 'occupied', p_status),
               hotel_id = p_hotel, type_id = p_type WHERE room_id = p_id;
    END IF;
END $$
DROP PROCEDURE IF EXISTS sp_room_delete $$
CREATE PROCEDURE sp_room_delete(IN p_id INT) DELETE FROM Room WHERE room_id = p_id $$

DROP PROCEDURE IF EXISTS sp_amenity_list $$
CREATE PROCEDURE sp_amenity_list(IN p_search VARCHAR(100), IN p_limit INT, IN p_offset INT)
    SELECT amenity_id, amenity_name FROM Amenity WHERE amenity_name LIKE CONCAT('%', p_search, '%')
     ORDER BY amenity_id DESC LIMIT p_limit OFFSET p_offset $$
DROP PROCEDURE IF EXISTS sp_amenity_save $$
CREATE PROCEDURE sp_amenity_save(IN p_id INT, IN p_name VARCHAR(60))
BEGIN
    IF p_id IS NULL THEN INSERT INTO Amenity (amenity_name) VALUES (p_name);
    ELSE UPDATE Amenity SET amenity_name = p_name WHERE amenity_id = p_id;
    END IF;
END $$
DROP PROCEDURE IF EXISTS sp_amenity_delete $$
CREATE PROCEDURE sp_amenity_delete(IN p_id INT) DELETE FROM Amenity WHERE amenity_id = p_id $$

DROP PROCEDURE IF EXISTS sp_roomtype_amenities $$
CREATE PROCEDURE sp_roomtype_amenities(IN p_type INT)
    SELECT a.amenity_id, a.amenity_name, t.type_name
      FROM RoomType t
      JOIN RoomType_Amenity ta ON ta.type_id = t.type_id
      JOIN Amenity a ON a.amenity_id = ta.amenity_id
     WHERE t.type_id = p_type ORDER BY a.amenity_name $$
DROP PROCEDURE IF EXISTS sp_roomtype_amenity_add $$
CREATE PROCEDURE sp_roomtype_amenity_add(IN p_type INT, IN p_amenity INT)
    INSERT INTO RoomType_Amenity (type_id, amenity_id) VALUES (p_type, p_amenity) $$
DROP PROCEDURE IF EXISTS sp_roomtype_amenity_remove $$
CREATE PROCEDURE sp_roomtype_amenity_remove(IN p_type INT, IN p_amenity INT)
    DELETE FROM RoomType_Amenity WHERE type_id = p_type AND amenity_id = p_amenity $$

DROP PROCEDURE IF EXISTS sp_service_list $$
CREATE PROCEDURE sp_service_list(IN p_search VARCHAR(100), IN p_limit INT, IN p_offset INT)
    SELECT s.service_id, s.service_name, s.price, s.hotel_id, h.name AS hotel_name
      FROM Service s JOIN Hotel h ON h.hotel_id = s.hotel_id
     WHERE s.service_name LIKE CONCAT('%', p_search, '%') OR h.name LIKE CONCAT('%', p_search, '%')
     ORDER BY s.service_id DESC LIMIT p_limit OFFSET p_offset $$
DROP PROCEDURE IF EXISTS sp_service_save $$
CREATE PROCEDURE sp_service_save(IN p_id INT, IN p_name VARCHAR(60), IN p_price DECIMAL(8,2), IN p_hotel INT)
BEGIN
    IF p_id IS NULL THEN
        INSERT INTO Service (service_name, price, hotel_id) VALUES (p_name, p_price, p_hotel);
    ELSE
        UPDATE Service SET service_name = p_name, price = p_price, hotel_id = p_hotel WHERE service_id = p_id;
    END IF;
END $$
DROP PROCEDURE IF EXISTS sp_service_delete $$
CREATE PROCEDURE sp_service_delete(IN p_id INT) DELETE FROM Service WHERE service_id = p_id $$

DROP PROCEDURE IF EXISTS sp_department_options $$
CREATE PROCEDURE sp_department_options()
    SELECT d.dept_id, CONCAT(h.name, ' / ', d.dept_name) AS label
      FROM Department d JOIN Hotel h ON h.hotel_id = d.hotel_id ORDER BY label $$

-- ==================== 7. EFFICIENCY STUDY ====================
-- Reservation page of one hotel, improved step by step.
DROP PROCEDURE IF EXISTS sp_eff_list_s0 $$
CREATE PROCEDURE sp_eff_list_s0()          -- all columns, all rows
    SELECT * FROM Reservation r
      JOIN Guest g ON g.guest_id = r.guest_id
      JOIN Reservation_Room rr ON rr.reservation_id = r.reservation_id
      JOIN Room rm ON rm.room_id = rr.room_id
      JOIN Hotel h ON h.hotel_id = rm.hotel_id $$
DROP PROCEDURE IF EXISTS sp_eff_list_s1 $$
CREATE PROCEDURE sp_eff_list_s1()          -- only needed columns, all rows
    SELECT r.reservation_id, r.check_in, r.check_out, r.status, r.total_amount,
           g.first_name, g.last_name, h.name, rm.room_number, h.hotel_id
      FROM Reservation r
      JOIN Guest g ON g.guest_id = r.guest_id
      JOIN Reservation_Room rr ON rr.reservation_id = r.reservation_id
      JOIN Room rm ON rm.room_id = rr.room_id
      JOIN Hotel h ON h.hotel_id = rm.hotel_id $$
DROP PROCEDURE IF EXISTS sp_eff_list_s2 $$
CREATE PROCEDURE sp_eff_list_s2(IN p_hotel INT)   -- + WHERE in the database
    SELECT r.reservation_id, r.check_in, r.check_out, r.status, r.total_amount,
           g.first_name, g.last_name, h.name, rm.room_number
      FROM Reservation r
      JOIN Guest g ON g.guest_id = r.guest_id
      JOIN Reservation_Room rr ON rr.reservation_id = r.reservation_id
      JOIN Room rm ON rm.room_id = rr.room_id
      JOIN Hotel h ON h.hotel_id = rm.hotel_id
     WHERE h.hotel_id = p_hotel $$
-- Step 3 (GROUP BY + LIMIT) is sp_reservation_list itself.

-- Raw rows that PHP would need to build the hotel report itself (only needed columns).
DROP PROCEDURE IF EXISTS sp_eff_report_raw $$
CREATE PROCEDURE sp_eff_report_raw()
BEGIN
    SELECT hotel_id, name, city, star_rating FROM Hotel;
    SELECT room_id, hotel_id, status FROM Room;
    SELECT reservation_id, room_id FROM Reservation_Room;
    SELECT reservation_id, status, total_amount FROM Reservation;
    SELECT reservation_id, amount FROM Payment;
    SELECT reservation_id, rating FROM Review;
END $$

-- Raw rows that PHP would need to find free rooms itself.
DROP PROCEDURE IF EXISTS sp_eff_search_raw $$
CREATE PROCEDURE sp_eff_search_raw()
BEGIN
    SELECT * FROM Room;
    SELECT * FROM RoomType;
    SELECT * FROM RoomType_Amenity;
    SELECT * FROM Amenity;
    SELECT * FROM Reservation_Room;
    SELECT * FROM Reservation;
END $$

DELIMITER ;
