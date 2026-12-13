<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';
require_role();
$size = 20;
$page = max(1, (int)($_GET['page'] ?? 1));
$status = ($_GET['status'] ?? '') ?: null;
$rows = call('sp_reservation_list', [
    role() === 'guest' ? user()['id'] : null,
    role() === 'receptionist' ? user()['hotel_id'] : null,
    $status, $size, ($page - 1) * $size,
]);

page_start(role() === 'guest' ? 'My reservations' : 'Reservations');
echo '<form class="card row"><label>Status <select name="status"><option value="">All</option>';
foreach (['confirmed', 'checked_in', 'completed', 'cancelled'] as $s) {
    echo "<option value=\"$s\"" . ($s === $status ? ' selected' : '') . '>' . label($s) . '</option>';
}
echo '</select></label><button>Filter</button></form>';
table($rows, ['reservation_id' => '#', 'guest_name' => 'Guest', 'hotel_name' => 'Hotel', 'rooms' => 'Rooms',
    'check_in' => 'Check-in', 'check_out' => 'Check-out', 'status' => 'Status', 'total_amount' => 'Total'],
    fn($r) => '<a href="reservation.php?id=' . (int)$r['reservation_id'] . '">Open</a>');
pager($page, count($rows), $size);
page_end();
