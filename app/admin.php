<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';
require_role('admin');

// entity => [title, id column, listed columns, form fields (in the order of sp_<entity>_save)]
$entities = [
    'hotel' => ['Hotels', 'hotel_id', ['hotel_id' => 'ID', 'name' => 'Name', 'city' => 'City', 'address' => 'Address', 'phone' => 'Phone', 'star_rating' => 'Stars'],
        ['name' => 'text', 'city' => 'text', 'address' => 'text', 'phone' => 'text', 'star_rating' => 'number']],
    'department' => ['Departments', 'dept_id', ['dept_id' => 'ID', 'dept_name' => 'Department', 'hotel_name' => 'Hotel'],
        ['dept_name' => 'text', 'hotel_id' => 'hotel']],
    'staff' => ['Staff', 'staff_id', ['staff_id' => 'ID', 'first_name' => 'First name', 'last_name' => 'Last name', 'role' => 'Role', 'position' => 'Position', 'username' => 'User name', 'salary' => 'Salary', 'hotel_name' => 'Hotel'],
        ['first_name' => 'text', 'last_name' => 'text', 'position' => 'text', 'role' => 'staffrole', 'hire_date' => 'date', 'salary' => 'number', 'username' => 'text', 'password' => 'password', 'dept_id' => 'dept']],
    'roomtype' => ['Room types', 'type_id', ['type_id' => 'ID', 'type_name' => 'Type', 'capacity' => 'Capacity', 'base_price' => 'Price per night'],
        ['type_name' => 'text', 'capacity' => 'number', 'base_price' => 'number']],
    'room' => ['Rooms', 'room_id', ['room_id' => 'ID', 'room_number' => 'Number', 'floor' => 'Floor', 'status' => 'Status', 'hotel_name' => 'Hotel', 'type_name' => 'Type'],
        ['room_number' => 'text', 'floor' => 'number', 'status' => 'roomstatus', 'hotel_id' => 'hotel', 'type_id' => 'type']],
    'amenity' => ['Amenities', 'amenity_id', ['amenity_id' => 'ID', 'amenity_name' => 'Amenity'], ['amenity_name' => 'text']],
    'service' => ['Services', 'service_id', ['service_id' => 'ID', 'service_name' => 'Service', 'price' => 'Price', 'hotel_name' => 'Hotel'],
        ['service_name' => 'text', 'price' => 'number', 'hotel_id' => 'hotel']],
];
$key = $_GET['e'] ?? 'hotel';
if (!isset($entities[$key])) $key = 'hotel';
[$title, $pk, $columns, $fields] = $entities[$key];
$q = trim($_GET['q'] ?? '');
$page = max(1, (int)($_GET['page'] ?? 1));
$size = 15;
$back = 'admin.php?' . http_build_query(['e' => $key, 'q' => $q, 'page' => $page]);

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    run_action(function () use ($key, $fields) {
        $do = $_POST['do'] ?? '';
        if ($do === 'delete') {
            call("sp_{$key}_delete", [(int)$_POST['id']]);
            return 'Record deleted.';
        }
        if ($do === 'amenity_add' || $do === 'amenity_remove') {
            call('sp_roomtype_' . $do, [(int)$_POST['type_id'], (int)$_POST['amenity_id']]);
            return 'Amenity list updated.';
        }
        $params = [($_POST['id'] ?? '') === '' ? null : (int)$_POST['id']];
        foreach ($fields as $name => $type) {
            $v = trim($_POST[$name] ?? '');
            $params[] = $type === 'password' ? ($v === '' ? null : password_hash($v, PASSWORD_BCRYPT)) : $v;
        }
        call("sp_{$key}_save", $params);
        return 'Record saved.';
    }, $back);
}

$rows = call("sp_{$key}_list", [$q, $size, ($page - 1) * $size]);
$edit = null;
foreach ($rows as $row) if (isset($_GET['edit']) && $row[$pk] == $_GET['edit']) $edit = $row;

function choices(string $type): array
{
    switch ($type) {
        case 'staffrole': return ['admin' => 'admin', 'receptionist' => 'receptionist'];
        case 'roomstatus': return ['available' => 'available', 'maintenance' => 'maintenance']; // occupied is set by check-in
        case 'hotel': return array_column(call('sp_hotel_options'), 'name', 'hotel_id');
        case 'dept': return array_column(call('sp_department_options'), 'label', 'dept_id');
        case 'type': return array_column(call('sp_roomtype_list', ['', 1000, 0]), 'type_name', 'type_id');
    }
    return [];
}

page_start('Administration - ' . $title);
echo '<p class="tabs">';
foreach ($entities as $k => $cfg) echo '<a class="' . ($k === $key ? 'on' : '') . "\" href=\"admin.php?e=$k\">{$cfg[0]}</a>";
echo '</p>';

echo '<h2>' . ($edit ? 'Edit record #' . (int)$edit[$pk] : 'Add a record') . '</h2><form method="post" class="card row">' . csrf_field();
echo '<input type="hidden" name="do" value="save"><input type="hidden" name="id" value="' . e($edit[$pk] ?? '') . '">';
foreach ($fields as $name => $type) {
    $value = $edit[$name] ?? '';
    echo '<label>' . e(ucfirst(str_replace(['_id', '_'], ['', ' '], $name)));
    if (in_array($type, ['staffrole', 'roomstatus', 'hotel', 'dept', 'type'], true)) {
        echo "<select name=\"$name\">";
        foreach (choices($type) as $v => $label) {
            echo '<option value="' . e($v) . '"' . ((string)$v === (string)$value ? ' selected' : '') . '>' . e($label) . '</option>';
        }
        echo '</select>';
    } else {
        $required = $type === 'password' ? ($edit ? ' placeholder="unchanged"' : ' required') : ' required';
        $step = $type === 'number' ? ' step="any"' : '';
        echo "<input type=\"$type\" name=\"$name\" value=\"" . e($value) . "\"$step$required>";
    }
    echo '</label>';
}
echo '<button>' . ($edit ? 'Update' : 'Add') . '</button></form>';

if ($key === 'roomtype' && $edit) {
    echo '<h2>Amenities of ' . e($edit['type_name']) . '</h2>';
    table(call('sp_roomtype_amenities', [(int)$edit[$pk]]), ['amenity_name' => 'Amenity'], fn($a) =>
        '<form method="post" class="inline">' . csrf_field() . '<input type="hidden" name="do" value="amenity_remove">'
        . '<input type="hidden" name="type_id" value="' . (int)$edit[$pk] . '"><input type="hidden" name="amenity_id" value="' . (int)$a['amenity_id'] . '"><button>Remove</button></form>');
    echo '<form method="post" class="row">' . csrf_field() . '<input type="hidden" name="do" value="amenity_add"><input type="hidden" name="type_id" value="' . (int)$edit[$pk] . '"><label>Amenity <select name="amenity_id">';
    foreach (call('sp_amenity_list', ['', 1000, 0]) as $a) echo '<option value="' . (int)$a['amenity_id'] . '">' . e($a['amenity_name']) . '</option>';
    echo '</select></label><button>Add amenity</button></form>';
}

echo '<h2>Records</h2><form class="row"><input type="hidden" name="e" value="' . e($key) . '"><input name="q" value="' . e($q) . '" placeholder="search"><button>Search</button></form>';
table($rows, $columns, fn($r) =>
    '<a class="button secondary" href="admin.php?' . e(http_build_query(['e' => $key, 'q' => $q, 'page' => $page, 'edit' => $r[$pk]])) . '">Edit</a> '
    . '<form method="post" class="inline danger" onsubmit="return confirm(\'Delete this record?\')">' . csrf_field()
    . '<input type="hidden" name="do" value="delete"><input type="hidden" name="id" value="' . (int)$r[$pk] . '"><button>Delete</button></form>');
pager($page, count($rows), $size);
page_end();
