<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';
require_role();
$u = user();
page_start('Dashboard');
?>
<div class="cards">
  <div class="card"><small>Role</small><b><?= e(ucfirst($u['role'])) ?></b><?= $u['hotel_name'] ? e($u['hotel_name']) : '' ?></div>
  <div class="card"><small>Logged in since</small><b><?= date('H:i:s', $_SESSION['login_time']) ?></b><?= date('Y-m-d', $_SESSION['login_time']) ?></div>
  <div class="card"><small>Pages viewed</small><b><?= (int)$_SESSION['page_views'] ?></b>in this session</div>
  <div class="card"><small>Last activity</small><b><?= date('H:i:s', $_SESSION['last_activity']) ?></b>30 min idle limit</div>
</div>
<?php if ($u['role'] !== 'admin'): ?>
<div class="card quick">
  <div><h2>Plan your next stay</h2><span class="muted">Search free rooms by date.</span></div>
  <a class="button" href="rooms.php">Search rooms</a>
</div>
<?php endif; ?>
<h2>Current activity in this session</h2>
<?php
table(array_map(fn($a) => ['t' => $a[0], 'p' => $a[1]], $_SESSION['activity']), ['t' => 'Time', 'p' => 'Page']);
page_end();
