<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';
require_role('guest', 'receptionist');
$staff = role() === 'receptionist';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $back = 'rooms.php?' . $_SERVER['QUERY_STRING'];
    check_csrf();
    try {
        $guestId = user()['id'];
        if ($staff) {
            $found = call('sp_guest_find', [trim($_POST['guest'] ?? '')]);
            if (!$found) { flash('error', 'No guest with this user name or e-mail.'); redirect($back); }
            $guestId = (int)$found[0]['guest_id'];
        }
        $new = call('sp_reservation_create', [$guestId, $staff ? user()['id'] : null,
                    (int)$_POST['room_id'], $_POST['in'], $_POST['out']]);
        flash('ok', 'Reservation #' . $new[0]['reservation_id'] . ' was created.');
        redirect('reservation.php?id=' . $new[0]['reservation_id']);
    } catch (mysqli_sql_exception $ex) {
        flash('error', db_message($ex));
        redirect($back);
    }
}

$hotel = $staff ? user()['hotel_id'] : (int)($_GET['hotel'] ?? 1);
$in = $_GET['in'] ?? date('Y-m-d');
$out = $_GET['out'] ?? date('Y-m-d', strtotime('+3 days'));
$guests = max(1, (int)($_GET['guests'] ?? 2));

page_start('Search available rooms');
echo '<form class="card row">';
if (!$staff) {
    echo '<label>Hotel <select name="hotel">';
    foreach (call('sp_hotel_options') as $h) {
        echo '<option value="' . $h['hotel_id'] . '"' . ($h['hotel_id'] == $hotel ? ' selected' : '') . '>' . e($h['name']) . '</option>';
    }
    echo '</select></label>';
}
echo '<label>Check-in <input type="date" name="in" value="' . e($in) . '" min="' . date('Y-m-d') . '"></label>';
echo '<label>Check-out <input type="date" name="out" value="' . e($out) . '"></label>';
echo '<label>Guests <input type="number" name="guests" min="1" max="9" value="' . $guests . '"></label><button>Search</button></form>';

if ($out <= $in) {
    echo '<p class="msg error">Check-out must be after check-in.</p>';
} else {
    $rooms = call('sp_search_rooms', [$hotel, $in, $out, $guests]);
    echo '<p>' . count($rooms) . ' available room(s).</p>';
    table($rooms, ['room_number' => 'Room', 'type_name' => 'Type', 'capacity' => 'Guests', 'amenities' => 'Amenities',
        'base_price' => 'Per night', 'stay_price' => 'Stay total'], function ($r) use ($staff, $in, $out) {
        $guest = $staff ? '<input name="guest" placeholder="guest user name / e-mail" required>' : '';
        return '<form method="post" class="inline">' . csrf_field() . $guest
            . '<input type="hidden" name="room_id" value="' . (int)$r['room_id'] . '">'
            . '<input type="hidden" name="in" value="' . e($in) . '"><input type="hidden" name="out" value="' . e($out) . '">'
            . '<button>Book</button></form>';
    });
}
page_end();
