<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';
require_role();
$hotel = (int)($_GET['hotel'] ?? (user()['hotel_id'] ?? 1));
$size = 20;
$page = max(1, (int)($_GET['page'] ?? 1));
$rows = call('sp_hotel_reviews', [$hotel, $size, ($page - 1) * $size]);
page_start('Hotel reviews');
echo '<form class="card row"><label>Hotel <select name="hotel">';
foreach (call('sp_hotel_options') as $h) {
    echo '<option value="' . $h['hotel_id'] . '"' . ($h['hotel_id'] == $hotel ? ' selected' : '') . '>' . e($h['name']) . '</option>';
}
echo '</select></label><button>Show</button></form>';
table($rows, ['review_date' => 'Date', 'first_name' => 'Guest', 'rooms' => 'Room(s)', 'rating' => 'Rating', 'comment' => 'Comment']);
pager($page, count($rows), $size);
page_end();
