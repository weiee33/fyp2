<?php
declare(strict_types=1);
require dirname(__DIR__) . '/src/bootstrap.php';

use LocalLife\{ApiException, Auth, Config, Security, SupabaseClient, Workspace};

$formRecovery = []; $recoverResource = false;
$error = null; $admin = null; $data = []; $detail = null; $factors = [];
$page = is_string($_GET['page'] ?? null) ? $_GET['page'] : 'dashboard';
$publicPages = ['login','signup','verify-email','forgot','callback'];
$resources = ['users','providers','completions','categories','bookings','reviews','disputes','refunds','audit','payouts', 'cashouts'];
$titles = ['dashboard'=>'Overview','users'=>'User management','providers'=>'Provider verification','completions'=>'Provider completion','categories'=>'Service categories','bookings'=>'Bookings & orders','reviews'=>'Review moderation','disputes'=>'Disputes','refunds'=>'Refund requests','analytics'=>'Analytics & reports','audit'=>'Audit trail','login'=>'Welcome back','signup'=>'Activate admin account','mfa'=>'Verify your identity','forgot'=>'Reset your password','reset'=>'Choose a new password','callback'=>'Account verification','document'=>'Credential document','payouts'=>'Provider Payouts & Cashouts', 'cashouts'=>'Provider Cashouts'];
$redirect = static function(string $destination): never { header('Location: ' . $destination, true, 303); exit; };
$titles['support-photo'] = 'Support photo';
$titles['verify-email'] = 'Verify your email';
$titles['team'] = 'Admin team';
$titles['disputes'] = 'Support & disputes';
try {
    $config = new Config(dirname(__DIR__));
    Security::start($config);
    $api = new SupabaseClient($config); $auth = new Auth($api, $config);
    foreach ([$_GET,$_POST] as $input) { foreach ($input as $value) { if (!is_string($value)) { throw new ApiException(400,'Invalid request data.'); } } }
    if (!isset($titles[$page])) { http_response_code(404); $page='dashboard'; throw new ApiException(404,'Page not found.'); }
    if ($_SERVER['REQUEST_METHOD'] === 'POST') {
        Security::checkCsrf();
        $action = is_string($_POST['action'] ?? null) ? $_POST['action'] : '';
        if ($action === 'login') { $auth->login(trim((string)($_POST['email'] ?? '')), (string)($_POST['password'] ?? '')); $redirect(url('mfa')); }
        if ($action === 'signup') {
            $auth->signup(trim((string)($_POST['email'] ?? '')),(string)($_POST['password'] ?? ''),(string)($_POST['confirm'] ?? ''));
            if(!empty($_SESSION['auth'])) { $redirect(url('mfa')); }
            $_SESSION['flash']='Check your email and enter its verification code. You will then set up your authenticator for admin sign-in.';
            $redirect(url('verify-email'));
        }
        if ($action === 'verify_email') { $auth->verifyEmailCode(trim((string)($_POST['code'] ?? ''))); $redirect(url('mfa')); }
        if ($action === 'resend_email') { $auth->resendEmailCode((string)($_POST['email'] ?? '')); $_SESSION['flash']='If confirmation is pending, a new email is on its way. Use its newest code.'; $redirect(url('verify-email')); }
        if ($action === 'logout') { $auth->logout(); $redirect(url('login')); }
        if ($action === 'recover') { $auth->recover(trim((string)($_POST['email'] ?? ''))); $_SESSION['flash']='If this account is registered, a reset link will arrive by email. Open it in this browser.'; $redirect(url('forgot')); }
        if ($action === 'enroll') { $auth->enroll(); $redirect(url('mfa')); }
        if ($action === 'verify') { $auth->verify((string)($_POST['factor_id'] ?? ''), trim((string)($_POST['code'] ?? ''))); $redirect(url(!empty($_SESSION['password_recovery']) ? 'reset' : 'dashboard')); }
        if ($action === 'reset') { $auth->resetPassword((string)($_POST['password'] ?? ''), (string)($_POST['confirm'] ?? '')); $_SESSION['flash']='Password updated. Sign in with your new password.'; $redirect(url('login')); }
        $admin = $auth->requireSession();
        if (str_starts_with($action, 'invitation_')) {
            if (($admin['role_level'] ?? '') !== 'super_admin') { throw new ApiException(403,'Only a Super Admin can manage administrator invitations.'); }
            $operation = substr($action, strlen('invitation_'));
            if (!is_string($_POST['email'] ?? '') || !is_string($_POST['role_level'] ?? 'staff')) { throw new ApiException(400,'Enter a valid email address and admin role.'); }
            $email = strtolower(trim($_POST['email'] ?? ''));
            $role = $_POST['role_level'] ?? 'staff';
            $invitationVersion = $_POST['version'] ?? null;
            if (!in_array($operation, ['create','renew','revoke'], true) || !filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email)>254 || !in_array($role,['staff','super_admin'],true)) { throw new ApiException(400,'Enter a valid email address and admin role.'); }
            if ($operation !== 'create' && (!is_string($invitationVersion) || !preg_match('/^[a-f0-9]{32}$/',$invitationVersion))) { throw new ApiException(400,'Refresh the invitation before trying again.'); }
            $result = $api->rpc('admin_invitation_manage', ['p_action'=>$operation,'p_email'=>$email,'p_role'=>$role,'p_version'=>$operation==='create'?null:$invitationVersion]);
            $_SESSION['flash'] = $result['message'];
            $redirect(url('team'));
        }
        if ($action === 'refund_process') {
            $recoverResource=true;
            $result=$api->request('POST','/functions/v1/admin-refund',['refund_id'=>Security::uuid((string)($_POST['record_id'] ?? ''))],$_SESSION['auth']['access_token']);
            $_SESSION['flash']=$result['message'];
            $redirect(url('refunds',['id'=>$_POST['record_id']]));
        }
        $mutations = ['user_status','provider_verify','certificate_verify','category_save','category_delete','booking_status','review_moderate','dispute_open','dispute_resolve','provider_support_reply','refund_request','payout_approve', 'cashout_approve', 'cashout_reject'];
        
        if ($action === 'cashout_approve' || $action === 'cashout_reject') {
            $recoverResource = true;
            $id = Security::uuid(trim((string)($_POST['record_id'] ?? '')));
            $reason = trim((string)($_POST['reason'] ?? ''));
            if ($action === 'cashout_reject' && mb_strlen($reason) < 5) {
                throw new ApiException(400, 'Please provide a valid reason for rejection.');
            }
            $result = $api->rpc('admin_process_cashout', [
                'p_action' => $action,
                'p_record_id' => $id,
                'p_reason' => $reason === '' ? null : $reason,
            ]);
            $_SESSION['flash'] = $result['message'] ?? 'Cashout request updated.';
            $redirect(url('payouts'));
        }

        if (!in_array($action, $mutations, true)) { throw new ApiException(400,'Unknown action.'); }
        $recoverResource = in_array($page,$resources,true) && (!empty($_GET['id']) || ($page==='categories' && isset($_GET['new'])));
        $id = trim((string)($_POST['record_id'] ?? ''));
        $version = $_POST['version'] ?? null;
        if ($version === '') { $version = null; }
        if ($version !== null && (!is_string($version) || !preg_match('/^[a-f0-9]{32}$/', $version))) { throw new ApiException(400,'Invalid record version.'); }
        $payload = array_intersect_key($_POST, array_flip(['reason','active','status','verified','name','description','color','display_order','decision','subject','amount']));
        foreach ($payload as $value) { if (!is_string($value)) { throw new ApiException(400,'Invalid form data.'); } }
        if ($action === 'category_save') {
            $categoryName = trim((string)($_POST['name'] ?? ''));
            if (mb_strlen($categoryName) < 2 || mb_strlen($categoryName) > 100) {
                throw new ApiException(400, 'Category name must be between 2 and 100 characters.');
            }
            $payload['name'] = $categoryName;

            $iconMap = [
                '🚰 Plumbing' => 'Icons.plumbing',
                '🔥 Water Heater' => 'Icons.water_heater',
                '⚡ Electrical' => 'Icons.electrical_services',
                '💡 Lighting' => 'Icons.lightbulb_outline',
                '🏠 Smart Home' => 'Icons.smart_toy_outlined',
                '❄️ Air-Conditioning' => 'Icons.ac_unit',
                '🧹 Home Cleaning' => 'Icons.cleaning_services',
                '🪟 Window Cleaning' => 'Icons.window_outlined',
                '🔧 Handyman' => 'Icons.handyman',
                '🛠️ Home Repair' => 'Icons.home_repair_service',
                '🎨 Painting' => 'Icons.format_paint',
                '🧱 Renovation' => 'Icons.foundation',
                '🪚 Carpentry' => 'Icons.carpenter',
                '🐜 Pest Control' => 'Icons.pest_control',
                '🌿 Gardening' => 'Icons.grass',
                '🚚 Moving' => 'Icons.local_shipping',
                '📦 Delivery' => 'Icons.inventory_2_outlined',
                '🧊 Appliance Repair' => 'Icons.kitchen',
                '🏚️ Roofing' => 'Icons.roofing',
                '💧 Waterproofing' => 'Icons.water_damage',
                '📹 Security' => 'Icons.security',
                '🔐 Locksmith' => 'Icons.lock_outline',
                '🧺 Laundry' => 'Icons.local_laundry_service',
                '🐾 Pet Care' => 'Icons.pets',
                '🚗 Car Wash' => 'Icons.directions_car',
                '💻 IT Support' => 'Icons.computer',
                '💬 Consultation' => 'Icons.chat_bubble_outline',
            ];
            $iconOption = trim((string)($_POST['icon_option'] ?? ''));

            if ($iconOption === '' || $iconOption === 'None (no icon)') {
                $resolvedIcon = '';
            } elseif (isset($iconMap[$iconOption])) {
                $resolvedIcon = $iconMap[$iconOption];
            } elseif (in_array($iconOption, $iconMap, true)) {
                $resolvedIcon = $iconOption;
            } else {
                throw new ApiException(400, 'Choose a valid category icon.');
            }

            $payload['color'] = '#ea580c';
            $payload['icon_url'] = $resolvedIcon;
            $payload['parent_id'] = null;
        }
        $decisionRpc = in_array($action, ['user_status','provider_verify','certificate_verify','review_moderate'], true)
            ? 'admin_governance_decision' : 'admin_mutate';
        $result = $action==='provider_support_reply'
            ? $api->rpc('admin_reply_provider_ticket',['record_id'=>Security::uuid($id),'expected_version'=>$version,'payload'=>$payload])
            : $api->rpc($decisionRpc,['action_name'=>$action,'record_id'=>$id === '' ? null : Security::uuid($id),'expected_version'=>$version,'payload'=>$payload]);
        $_SESSION['flash']=$result['message'];
        if ($action==='refund_request') { $redirect(url('refunds',['id'=>$result['id']])); }
        $redirect(url(in_array($page,$resources,true) ? $page : 'dashboard',Workspace::filters($_GET)));
    }
    if ($page === 'callback') { $auth->callback((string)($_GET['code'] ?? '')); $redirect(url('mfa')); }
    if (!in_array($page,$publicPages,true)) {
        $admin = $auth->requireSession($page !== 'mfa');
        if ($page === 'team') {
            if (($admin['role_level'] ?? '') !== 'super_admin') { throw new ApiException(403,'Only a Super Admin can manage administrator invitations.'); }
            if (!is_string($_GET['q'] ?? '') || !is_scalar($_GET['p'] ?? 1)) { throw new ApiException(400,'Enter a valid search or page.'); }
            $data = $api->rpc('admin_team', ['p_search'=>mb_substr($_GET['q'] ?? '',0,100),'p_page'=>max(1,(int)($_GET['p'] ?? 1))]);
        }
        if ($page === 'support-photo') {
            $record=$api->rpc('admin_operations_detail',['resource'=>($_GET['source'] ?? '')==='provider'?'provider_support':'disputes','record_id'=>Security::uuid((string)($_GET['id'] ?? ''))]);
            $slot=(string)($_GET['slot'] ?? '');
            if (!preg_match('/^[0-2]$/',$slot)) { throw new ApiException(400,'Invalid photo.'); }
            $path=$record['attachment_paths'][(int)$slot] ?? null;
            if (!is_string($path) || !preg_match('~^[a-f0-9-]{36}/[a-f0-9-]{36}/[0-2]$~',$path)) { throw new ApiException(404,'Photo not found.'); }
            $signed=$api->request('POST','/storage/v1/object/sign/support-photos/'.$path,['expiresIn'=>60],$_SESSION['auth']['access_token']);
            $signedPath=$signed['signedURL'] ?? $signed['signedUrl'] ?? '';
            if (!str_starts_with($signedPath,'/object/sign/support-photos/')) { throw new ApiException(502,'Unable to open this photo.'); }
            $redirect($config->supabaseUrl.'/storage/v1'.$signedPath);
        }
        if ($page === 'document') {
            $document=$api->rpc('admin_document',['record_id'=>Security::uuid((string)($_GET['id'] ?? ''))]);
            $path=$document['path'];   
            $signed=$api->request('POST','/storage/v1/object/sign/certifications/'.$path,['expiresIn'=>60],$_SESSION['auth']['access_token']);
            $signedPath=$signed['signedURL'] ?? $signed['signedUrl'] ?? '';
            if (!str_starts_with($signedPath,'/object/sign/certifications/')) { throw new ApiException(502,'Unable to open this document.'); }
            $redirect($config->supabaseUrl.'/storage/v1'.$signedPath);
        }
        if ($page === 'mfa') {
            if ($admin['mfa_verified']) { $redirect(url(!empty($_SESSION['password_recovery']) ? 'reset' : 'dashboard')); }
            $factors=$auth->factors();
        } elseif ($page === 'reset' && empty($_SESSION['password_recovery'])) { $redirect(url('dashboard')); }
        elseif (in_array($page,['dashboard','analytics'],true)) {
            $from = (string)($_GET['from'] ?? date('Y-m-01')); $to = (string)($_GET['to'] ?? date('Y-m-d'));
            foreach ([$from,$to] as $date) {
                if (!preg_match('/^(\d{4})-(\d{2})-(\d{2})$/',$date,$parts) || !checkdate((int)$parts[2],(int)$parts[3],(int)$parts[1])) { throw new ApiException(400,'Use valid dates.'); }
            }
            $category=trim((string)($_GET['category_id'] ?? '')); $provider=trim((string)($_GET['provider_id'] ?? '')); $region=trim((string)($_GET['region'] ?? ''));
            if(mb_strlen($region)>100) { throw new ApiException(400,'Choose a valid region.'); }
            $data=$api->rpc('admin_analytics',['date_from'=>$from,'date_to'=>$to,'category_filter'=>$category===''?null:Security::uuid($category),'region_filter'=>$region===''?null:$region,'provider_filter'=>$provider===''?null:Security::uuid($provider)]);

            $withdrawalsTotal = 0.0;
            try {
                $withdrawalQuery = '/rest/v1/provider_withdrawals?select=amount,status,created_at&status=ilike.completed'
                    . '&created_at=gte.' . rawurlencode($from . 'T00:00:00+08:00')
                    . '&created_at=lte.' . rawurlencode($to . 'T23:59:59.999+08:00');
                if ($provider !== '') {
                    $withdrawalQuery .= '&provider_id=eq.' . rawurlencode(Security::uuid($provider));
                }
                $withdrawals = $api->request('GET', $withdrawalQuery, [], $_SESSION['auth']['access_token']);
                if (is_array($withdrawals)) {
                    foreach ($withdrawals as $w) {
                        $withdrawalsTotal += (float)($w['amount'] ?? 0);
                    }
                }
            } catch (Throwable $e) {
                error_log('Withdrawals query error: ' . $e->getMessage());
            }
            $data['withdrawals_total'] = $withdrawalsTotal;
        } elseif (in_array($page,$resources,true)) {
            [$data,$detail,$categoryChoices]=Workspace::resource($api,$page,$_GET);
            
            if ($page === 'payouts' && !empty($_GET['id'])) {
                $detail = null;
                foreach (($data['cashouts'] ?? []) as $c) {
                    if ($c['id'] === $_GET['id']) {
                        $detail = $c;
                        break;
                    }
                }
            }
        }
        if (isset($_GET['export'])) {
            if (!in_array($page,['analytics','bookings'],true)) { throw new ApiException(400,'Export is unavailable for this page.'); }
            if (!in_array($_GET['export'],$page==='analytics'?['1','csv','pdf']:['1','csv','print'],true)) { throw new ApiException(400,'Choose a supported report format.'); }
            if ($page==='analytics' && $_GET['export']==='pdf') {
                $pdf=\LocalLife\AnalyticsPdf::render($data);
                header('Content-Type: application/pdf');
                header('Content-Disposition: attachment; filename="local-life-service-assistant-analytics-'.$from.'-'.$to.'.pdf"');
                header('Content-Length: '.strlen($pdf));
                echo $pdf; exit;
            }
            if ($page==='bookings' && $data['total']>10000) { throw new ApiException(400,'Narrow your filters to export at most 10,000 bookings.'); }
            $reportItems=[];
            if($page==='bookings') {
                for($i=1;$i<=500;$i++) {
                    $chunk=$i===($data['page'] ?? 1)?$data:$api->rpc('admin_list',['resource'=>'bookings','search'=>mb_substr((string)($_GET['q'] ?? ''),0,100),'status_filter'=>(string)($_GET['status'] ?? ''),'page_number'=>$i]);
                    $reportItems=array_merge($reportItems,$chunk['items']);
                    if(count($reportItems)>10000) { throw new ApiException(400,'Narrow your filters to export at most 10,000 bookings.'); }
                    if(!$chunk['items'] || count($reportItems)>=$chunk['total']) {break;}
                }
                if($_GET['export']==='print') { require dirname(__DIR__).'/views/booking-report.php'; exit; }
            }
            $out=fopen('php://temp','w+'); fwrite($out,"\xEF\xBB\xBF");
            if($page==='analytics') {
                fputcsv($out,['Metric','Value'],',','"','');
                foreach($data as $key=>$value) { if(!is_array($value)) { fputcsv($out,[Security::csvCell($key),Security::csvCell($value)],',','"',''); } }
                fputcsv($out,[],',','"',''); fputcsv($out,['Refund request status (created in period)','Count','Amount MYR'],',','"','');
                foreach($data['refund_statuses'] ?? [] as $refundStatus) { fputcsv($out,['Refund requests: '.$refundStatus['status'],$refundStatus['count'],$refundStatus['amount']],',','"',''); }
                fputcsv($out,[],',','"',''); fputcsv($out,['Date','Bookings','New users (global)','Gross collected MYR','Confirmed refunds MYR'],',','"','');
                foreach($data['daily'] as $day) { fputcsv($out,[$day['date'],$day['bookings'],$day['users'],$day['gross_collected'] ?? 0,$day['refunded'] ?? 0],',','"',''); }
                fputcsv($out,[],',','"',''); fputcsv($out,['Service category','Bookings','Completed','Gross collected MYR'],',','"','');
                foreach($data['categories'] ?? [] as $categoryRow) { fputcsv($out,array_map([Security::class,'csvCell'],[$categoryRow['category_name'],$categoryRow['bookings'],$categoryRow['completed'],$categoryRow['gross_collected']]),',','"',''); }
                fputcsv($out,[],',','"',''); fputcsv($out,['Provider','Bookings','Completed','Overall rating'],',','"','');
                foreach($data['providers'] ?? [] as $providerRow) { fputcsv($out,array_map([Security::class,'csvCell'],[$providerRow['business_name'],$providerRow['bookings'],$providerRow['completed'],$providerRow['overall_rating']]),',','"',''); }
                fputcsv($out,[],',','"',''); fputcsv($out,['Filter','Value'],',','"','');
                foreach($data['selected_filters'] ?? [] as $filter=>$value) { fputcsv($out,[Security::csvCell($filter),Security::csvCell($value)],',','"',''); }
            } else {
                fputcsv($out,['Booking ID','Customer','Provider','Service','Scheduled','Status','Amount MYR'],',','"','');
                foreach($reportItems as $item) { fputcsv($out,array_map([Security::class,'csvCell'],[$item['booking_id'],$item['customer_name'],$item['provider_name'],$item['service_name'],$item['scheduled_datetime'],$item['status'] ?? $item['booking_status'],$item['total_amount']]),',','"',''); }
            }
            header('Content-Type: text/csv; charset=UTF-8'); header('Content-Disposition: attachment; filename="local-life-'.$page.'-'.date('Ymd').'.csv"');
            rewind($out);fpassthru($out);fclose($out); exit;
        }
    }
} catch (ApiException $exception) {
    if ($exception->apiCode==='ADMIN_ACTIVATION_PENDING') { $_SESSION['flash']=$exception->getMessage(); $redirect(url('login')); }
    if ($exception->apiCode==='EMAIL_CONFIRMATION_REQUIRED') { $_SESSION['flash']=$exception->getMessage(); $redirect(url('verify-email')); }
    if ($exception->apiCode==='MFA_REQUIRED') { $redirect(url('mfa')); }
    if ($exception->status===401 && !in_array($page,$publicPages,true)) { $_SESSION['flash']=$exception->getMessage(); $redirect(url('login')); }
    http_response_code($exception->status >= 400 && $exception->status < 600 ? $exception->status : 400);
    $error=$exception->getMessage();
    if ($recoverResource && $admin && in_array($exception->status,[400,409,422],true)) {
        try {
            [$data,$detail,$categoryChoices]=Workspace::resource($api,$page,$_GET);
            $formRecovery=Workspace::recovery($_POST);
            if ($exception->status===409 && ($_POST['action'] ?? '') !== 'refund_process') { $error=$exception->getMessage().' The latest details are shown below.'; }
        } catch (Throwable) {
            $data=[]; $detail=null;
            $error.=' Reopen the record to try again.';
        }
    }

    if ($page==='mfa' && !empty($_SESSION['auth'])) {
        try { $admin=$auth->requireSession(false); $factors=$auth->factors(); }
        catch (ApiException) { unset($_SESSION['auth'],$_SESSION['admin'],$_SESSION['enrollment']); $redirect(url('login')); }
    }
} catch (Throwable $exception) {
    http_response_code(500);
    $reference=bin2hex(random_bytes(4));
    error_log('Admin error '.$reference.' '.get_class($exception).' '.basename($exception->getFile()).':'.$exception->getLine());
    $error=isset($config) ? $exception->getMessage().' (Ref: '.$reference.')' : $exception->getMessage();
}
$flash=$_SESSION['flash'] ?? null; unset($_SESSION['flash']);
require dirname(__DIR__).'/views/layout.php';