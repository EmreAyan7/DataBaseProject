<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    check_csrf();
    $type = $_POST['type'] ?? 'guest';
    $rows = call($type === 'staff' ? 'sp_staff_login' : 'sp_guest_login', [trim($_POST['username'] ?? '')]);
    if ($rows && password_verify($_POST['password'] ?? '', $rows[0]['password_hash'])) {
        $r = $rows[0];
        login([
            'id' => (int)($r['staff_id'] ?? $r['guest_id']),
            'name' => $r['first_name'] . ' ' . $r['last_name'],
            'role' => $r['role'] ?? 'guest',
            'hotel_id' => isset($r['hotel_id']) ? (int)$r['hotel_id'] : null,
            'hotel_name' => $r['hotel_name'] ?? null,
        ]);
        redirect('index.php');
    }
    flash('error', 'Wrong user name or password.');
    redirect('login.php');
}

page_start('Log in');
?>
<form method="post" class="card narrow">
  <?= csrf_field() ?>
  <label>Account type <select name="type"><option value="guest">Guest</option><option value="staff">Staff (admin / receptionist)</option></select></label>
  <label>User name <input name="username" required></label>
  <label>Password <input type="password" name="password" required></label>
  <button>Log in</button>
</form>
<?php page_end();
