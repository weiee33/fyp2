<?php declare(strict_types=1); $record=$detail ?? []; $version=$record['version'] ?? null; $recordId = $page === 'payouts' ? ($record['id'] ?? null) : ($record[$ids[$page]] ?? null); ?>
<?php
$closeUrl=url($page,LocalLife\Workspace::filters($_GET));
$detailQuery=LocalLife\Workspace::filters($_GET)+($recordId?['id'=>$recordId]:['new'=>'1']);
$providerTicket=($record['source'] ?? '')==='provider';
if ($providerTicket) $detailQuery['source']='provider';
$detailAction=url($page,$detailQuery);
$detailHeading=$page==='categories'?($record?'Edit category':'New category'):($page==='providers'?($record['business_name'] ?? 'Provider'):(['users'=>'Account','completions'=>'Completion proof','bookings'=>'Booking','reviews'=>'Review','disputes'=>'Support request','refunds'=>'Refund','payouts'=>'Withdrawal Request'][$page] ?? 'Record Details'));
?>
<dialog open id="record-detail" class="record-dialog <?= $page==='refunds'?'refund-dialog':'' ?>" aria-labelledby="detail-title" data-record-dialog data-record-id="<?= e($recordId) ?>" data-recovery="<?= e(json_encode($formRecovery ?? [],JSON_THROW_ON_ERROR)) ?>">
<div class="record-heading"><div><h2 id="detail-title" tabindex="-1"><?= e($detailHeading) ?></h2><?php if($recordId): ?><span class="record-id"><?= e(substr($recordId,0,8)) ?></span><?php endif; ?></div><a class="icon-button" data-close-record href="<?= e($closeUrl) ?>" aria-label="Close details">&times;</a></div>
<?php if($page==='refunds' && !empty($flash)): ?><div role="status" class="notice <?= $record['status']==='Succeeded'?'notice-success':'info-card' ?>"><?= e($flash) ?></div><?php endif; ?>
<?php if($error): ?><div class="notice notice-error record-error" role="alert" tabindex="-1"><?= e($error) ?></div><?php endif; ?>
<nav class="record-sections" aria-label="Record sections" data-record-sections></nav>
<div class="detail-content">
<?php if($page==='users'): ?>
    <div class="detail-grid"><div><h3>Account information</h3><dl class="detail-list"><?php viewPair('Full name',$record['full_name']);viewPair('Email',$record['email']);viewPair('Phone',$record['phone']);viewPair('Role',ucfirst($record['role']));viewPair('Email verified',$record['email_verified']?'Yes':'No');viewPair('Joined',localDate($record['created_at']));viewPair('Last login',localDate($record['last_login_at'])); ?></dl></div><div><h3>Account access</h3><p class="section-note">Current status: <?= badge($record['is_active']?'Active':'Suspended') ?></p><?php if($record['role']==='admin'): ?><div class="info-card">Administrator access cannot be suspended from this screen.</div><?php else: ?><form class="stack-form" method="post" action="<?= e($detailAction) ?>" <?= $record['is_active']?'data-confirm="Suspend this account? The user will lose access to the application."':'' ?>><?= viewFields('user_status',$recordId,$version) ?><input type="hidden" name="active" value="<?= $record['is_active']?'false':'true' ?>"><?php viewReason('account-reason'); ?><button class="button <?= $record['is_active']?'button-danger':'button-primary' ?>"><?= $record['is_active']?'Suspend account':'Reactivate account' ?></button></form><?php endif; ?></div></div>
    <h3 class="section-divider">Account action history</h3><?php if(empty($record['actions'])): ?><p class="muted">No account status changes have been recorded.</p><?php else: ?><ol class="timeline"><?php foreach($record['actions'] as $entry): ?><li><strong><?= e($entry['action_type']) ?></strong><time><?= e(localDate($entry['created_at'])) ?></time><p><?= e($entry['reason']) ?></p></li><?php endforeach; ?></ol><?php endif; ?>
<?php elseif($page==='providers'): ?>
    <div class="detail-grid"><div><h3>Business profile</h3><dl class="detail-list"><?php viewPair('Owner',$record['full_name']);viewPair('Email',$record['email']);if (!empty($record['business_license'])) { viewPair('Business licence',$record['business_license']); }viewPair('Location',trim(($record['city'] ?? '').', '.($record['region'] ?? ''),', '));viewPair('Experience',($record['years_experience'] ?? 0).' years');viewPair('Service radius',($record['service_radius_km'] ?? 0).' km');viewPair('Customer rating',($record['overall_rating'] ?? 0).' / 5 · '.($record['total_reviews'] ?? 0).' reviews'); ?></dl><p class="preserve-text muted"><?= e($record['bio'] ?? '') ?></p></div><div><h3>Verification decision</h3><p class="section-note">Current status: <?= badge($record['verification_status']) ?></p><?php if(!empty($record['rejection_reason'])): ?><div class="notice notice-warning"><?= e($record['rejection_reason']) ?></div><?php endif; ?><form method="post" action="<?= e($detailAction) ?>" class="stack-form"><?= viewFields('provider_verify',$recordId,$version) ?><div><label for="provider-status">Decision</label><select name="status" id="provider-status" required><option value="">Choose a decision</option><option value="Verified">Approve provider</option><option value="Rejected">Reject application</option><option value="Pending">Return to pending review</option></select></div><?php viewReason('provider-reason','Review notes / reason'); ?><p class="field-note">Review the licence or a current verified credential before approval.</p><button class="button button-primary">Save verification decision</button></form></div></div>
    <h3 class="section-divider">Credentials & certifications</h3><?php if(empty($record['certifications'])): ?><div class="inline-empty">No credentials have been submitted by this provider.</div><?php else: ?><div class="credential-grid"><?php foreach($record['certifications'] as $certificate): $expired=!empty($certificate['expiry_date']) && $certificate['expiry_date']<date('Y-m-d'); ?><article class="credential-card"><div class="credential-heading"><?= viewIcon('shield') ?><h4><?= e($certificate['certification_name']) ?></h4><?= badge($expired?'Expired':($certificate['is_verified']?'Verified':'Unverified')) ?></div><dl class="detail-list"><?php viewPair('Issuer',$certificate['issuer']);viewPair('Expires',$certificate['expiry_date']?localDate($certificate['expiry_date'],'d M Y'):'No expiry supplied'); ?></dl><?php if(!empty($certificate['file_url'])): ?><a class="text-link" href="<?= e(url('document',['id'=>$certificate['certification_id']])) ?>" target="_blank" rel="noopener noreferrer">Open credential document ↗</a><?php else: ?><span class="muted">No document supplied</span><?php endif; ?><?php if($certificate['is_verified'] || (!$expired && !empty($certificate['file_url']))): ?><form method="post" action="<?= e($detailAction) ?>" class="stack-form credential-form"><?= viewFields('certificate_verify',$certificate['certification_id'],$certificate['version']) ?><input type="hidden" name="verified" value="<?= $certificate['is_verified']?'false':'true' ?>"><?php viewReason('cert-reason-'.$certificate['certification_id'],'Document review notes'); ?><button class="button button-secondary button-small"><?= $certificate['is_verified']?'Remove verification':'Verify credential' ?></button></form><?php else: ?><p class="field-note">A current credential document is required before verification.</p><?php endif; ?></article><?php endforeach; ?></div><?php endif; ?>
    <div class="detail-grid section-divider"><div><h3>Working hours</h3><?php if(empty($record['hours'])): ?><p class="muted">Working hours have not been supplied.</p><?php else: ?><dl class="detail-list"><?php $days=['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];foreach($record['hours'] as $hour): viewPair($days[(int)$hour['day_of_week']] ?? 'Day '.$hour['day_of_week'],$hour['is_active']?substr((string)$hour['start_time'],0,5).'–'.substr((string)$hour['end_time'],0,5):'Closed');endforeach; ?></dl><?php endif; ?></div><div><h3>Portfolio</h3><?php if(empty($record['portfolio'])): ?><p class="muted">No portfolio items supplied.</p><?php else: ?><?php foreach($record['portfolio'] as $portfolio): ?><article class="portfolio-item"><strong><?= e($portfolio['title']) ?></strong><p><?= e($portfolio['description']) ?></p><?php viewSafeLink($portfolio['image_url'],'View portfolio image'); ?></article><?php endforeach; ?><?php endif; ?></div></div>
<?php elseif($page==='completions'): ?>
    <div class="detail-grid">
        <div>
            <h3>Completion details</h3>
            <dl class="detail-list">
                <?php viewPair('Provider', $record['provider_name'] ?? 'Unknown Provider'); ?>
                <?php viewPair('Service', ($record['service_name'] ?? '') !== '' ? $record['service_name'] : '—'); ?>
                <?php viewPair('Submitted', localDate($record['created_at'], 'd M Y H:i')); ?>
                <?php viewPair('Scheduled', !empty($record['scheduled_datetime']) ? localDate($record['scheduled_datetime'], 'd M Y H:i') : '—'); ?>
                <?php viewPair('Address', ($record['customer_address'] ?? '') !== '' ? $record['customer_address'] : '—'); ?>
                <?php if ($record['total_amount'] !== null): viewPair('Booking amount', money($record['total_amount'])); endif; ?>
            </dl>
            <?php if (!empty($record['booking_id'])): ?>
                <p><a class="text-link" href="<?= e(url('bookings', ['id' => $record['booking_id']])) ?>">View linked booking →</a></p>
            <?php endif; ?>
        </div>
        <div>
            <h3>Completion notes</h3>
            <?php if (trim((string)($record['completion_notes'] ?? '')) !== ''): ?>
                <div class="info-card">
                    <p class="preserve-text"><?= e($record['completion_notes']) ?></p>
                </div>
            <?php else: ?>
                <p class="muted">No written completion notes supplied.</p>
            <?php endif; ?>
        </div>
    </div>
    <h3 class="section-divider">Completion photos</h3>
    <?php $photos = is_array($record['completion_photos'] ?? null) ? $record['completion_photos'] : []; ?>
    <?php if (empty($photos)): ?>
        <div class="inline-empty">No completion photos have been uploaded for this booking.</div>
    <?php else: ?>
        <div class="credential-grid">
            <?php foreach ($photos as $index => $photoUrl): ?>
                <article class="credential-card">
                    <div class="credential-heading">
                        <?= viewIcon('eye') ?>
                        <h4>Photo <?= (int)$index + 1 ?></h4>
                    </div>
                    <?php viewSafeLink($photoUrl, 'Open full photo'); ?>
                </article>
            <?php endforeach; ?>
        </div>
    <?php endif; ?>
<?php elseif($page==='categories'): ?>
    <?php
        $presetIcons = [
            'Icons.plumbing' => '🚰 Plumbing',
            'Icons.water_heater' => '🔥 Water Heater',
            'Icons.electrical_services' => '⚡ Electrical',
            'Icons.lightbulb_outline' => '💡 Lighting',
            'Icons.smart_toy_outlined' => '🏠 Smart Home',
            'Icons.ac_unit' => '❄️ Air-Conditioning',
            'Icons.cleaning_services' => '🧹 Home Cleaning',
            'Icons.window_outlined' => '🪟 Window Cleaning',
            'Icons.handyman' => '🔧 Handyman',
            'Icons.home_repair_service' => '🛠️ Home Repair',
            'Icons.format_paint' => '🎨 Painting',
            'Icons.foundation' => '🧱 Renovation',
            'Icons.carpenter' => '🪚 Carpentry',
            'Icons.pest_control' => '🐜 Pest Control',
            'Icons.grass' => '🌿 Gardening',
            'Icons.local_shipping' => '🚚 Moving',
            'Icons.inventory_2_outlined' => '📦 Delivery',
            'Icons.kitchen' => '🧊 Appliance Repair',
            'Icons.roofing' => '🏚️ Roofing',
            'Icons.water_damage' => '💧 Waterproofing',
            'Icons.security' => '📹 Security',
            'Icons.lock_outline' => '🔐 Locksmith',
            'Icons.local_laundry_service' => '🧺 Laundry',
            'Icons.pets' => '🐾 Pet Care',
            'Icons.directions_car' => '🚗 Car Wash',
            'Icons.computer' => '💻 IT Support',
            'Icons.chat_bubble_outline' => '💬 Consultation',
        ];
        $currentIcon = isset($_GET['clear_icon']) ? '' : (string)($record['icon_url'] ?? '');
        $currentIconLabel = $presetIcons[$currentIcon] ?? $currentIcon;
    ?>
    <form method="post" action="<?= e($detailAction) ?>" class="category-form">
        <?= viewFields('category_save',$recordId,$version) ?>
        <div class="form-grid">
            <div class="span-two">
                <label for="category-name">Category name <span class="required">*</span></label>
                <input id="category-name" name="name" required minlength="2" maxlength="100" value="<?= e($record['category_name'] ?? '') ?>" placeholder="e.g. Air-conditioning">
            </div>
            <div class="span-two">
                <label for="category-description">Description</label>
                <textarea id="category-description" name="description" rows="3" maxlength="500" placeholder="Describe the services customers can find in this category."><?= e($record['description'] ?? '') ?></textarea>
            </div>
            <div>
                <label for="category-status">Status</label>
                <select id="category-status" name="active">
                    <option value="true" <?= ($record['is_active'] ?? true)?'selected':'' ?>>Active</option>
                    <option value="false" <?= !($record['is_active'] ?? true)?'selected':'' ?>>Inactive</option>
                </select>
            </div>
            <div>
                <label for="category-order">Display order</label>
                <input type="number" id="category-order" name="display_order" value="<?= e($record['display_order'] ?? 0) ?>" min="0" max="9999" step="1" required>
                <p class="field-note">Lower numbers appear first.</p>
            </div>
            <div class="span-two">
                <label for="category-icon-input">Category icon</label>
                <div style="display: flex; gap: 8px; align-items: center;">
                    <input
                        type="text"
                        id="category-icon-input"
                        name="icon_option"
                        list="category-icon-datalist"
                        autocomplete="off"
                        value="<?= e($currentIconLabel) ?>"
                        placeholder="Select or type to search (e.g. Plumbing, Clean, AC)..."
                        style="flex: 1;"
                    >
                    <?php if ($currentIconLabel !== ''): ?>
                        <a class="button button-secondary button-small" href="<?= e(url('categories', LocalLife\Workspace::filters($_GET) + ($recordId ? ['id' => $recordId, 'clear_icon' => '1'] : ['new' => '1']))) ?>">Clear</a>
                    <?php endif; ?>
                </div>
                <datalist id="category-icon-datalist">
                    <option value="None (no icon)"></option>
                    <?php foreach($presetIcons as $val => $label): ?>
                        <option value="<?= e($label) ?>"></option>
                    <?php endforeach; ?>
                </datalist>
                <p class="field-note">Delete text (Ctrl+A, Backspace) or click Clear to view all icons, or type to filter.</p>
            </div>
        </div>
        <div class="form-actions">
            <button class="button button-primary"><?= $record?'Save category':'Create category' ?></button>
            <a class="button button-secondary" href="<?= e($closeUrl) ?>" data-close-record>Cancel</a>
        </div>
    </form>
    <?php if($record): ?><div class="danger-zone"><div><h3>Delete category</h3><p>Categories with services or subcategories must be deactivated to preserve history.</p></div><form method="post" action="<?= e($detailAction) ?>"><?= viewFields('category_delete',$recordId,$version) ?><button class="button button-danger">Delete category</button></form></div><?php endif; ?>
<?php elseif($page==='bookings'): ?>
    <div class="booking-summary"><div><?= badge($record['status'] ?? $record['booking_status']) ?><h3><?= e($record['service_name']) ?></h3><p><?= e($record['customer_name']) ?> <span class="muted">with</span> <?= e($record['provider_name']) ?></p></div><div class="booking-amount"><span>Total amount</span><strong><?= e(money($record['total_amount'])) ?></strong></div></div>
    <div class="detail-grid"><div><h3>Service details</h3><dl class="detail-list"><?php viewPair('Scheduled',localDate($record['scheduled_datetime']));viewPair('Address',$record['customer_address']);viewPair('Urgency',$record['urgency']);viewPair('Created',localDate($record['created_at']));viewPair('Instructions',$record['special_instructions']); if(!empty($record['cancellation_reason'])) viewPair('Cancellation reason',$record['cancellation_reason']); ?></dl></div><div><h3>Administrative status update</h3><?php $transitions=['Pending'=>['Confirmed','Cancelled'],'Confirmed'=>['In-Progress','Cancelled'],'In-Progress'=>['Completed','Cancelled']]; $next=$transitions[$record['status'] ?? $record['booking_status']] ?? []; if($next): ?><form class="stack-form" method="post" action="<?= e($detailAction) ?>"><?= viewFields('booking_status',$recordId,$version) ?><div><label for="booking-status">Next status</label><select name="status" id="booking-status" required><option value="">Choose next status</option><?php foreach($next as $status): ?><option value="<?= e($status) ?>"><?= e($status) ?></option><?php endforeach; ?></select></div><?php viewReason('booking-reason'); ?><p class="field-note">Confirmation opens payment for customer requests. Payment is required before service starts. Cancellation does not refund payment.</p><button class="button button-primary">Update booking</button></form><?php else: ?><div class="info-card">This booking is <?= e(strtolower($record['status'] ?? $record['booking_status'])) ?> and has no further status transitions. Use dispute handling to review any outstanding issue.</div><?php endif; ?></div></div>
    <?php require __DIR__.'/refund-payment.php'; ?>
    <div class="detail-grid section-divider"><div><h3>Booking history</h3><?php if(empty($record['history'])): ?><p class="muted">No status changes recorded.</p><?php else: ?><ol class="timeline"><?php foreach($record['history'] as $entry): ?><li><strong><?= e($entry['previous_status'] ?? 'Created') ?> → <?= e($entry['new_status']) ?></strong><time><?= e(localDate($entry['created_at'])) ?></time><p><?= e($entry['notes'] ?? '') ?></p></li><?php endforeach; ?></ol><?php endif; ?></div><div><h3>Dispute handling</h3><?php $openDispute=false; foreach(($record['disputes'] ?? []) as $dispute): if(in_array($dispute['status'],['Open','Under Review'],true)) $openDispute=true; ?><div class="dispute-summary"><a class="text-link" href="<?= e(url('disputes',['id'=>$dispute['dispute_id']])) ?>"><?= e($dispute['subject']) ?></a><?= badge($dispute['status']) ?></div><?php endforeach; ?><?php if(!$openDispute): ?><form class="stack-form" method="post" action="<?= e($detailAction) ?>"><?= viewFields('dispute_open',$recordId,$version) ?><div><label for="dispute-subject">Issue title</label><input id="dispute-subject" name="subject" minlength="3" maxlength="150" required placeholder="Briefly describe the issue"></div><?php viewReason('dispute-description','Issue details'); ?><button class="button button-secondary">Open dispute</button></form><?php else: ?><p class="field-note">An open dispute already exists. Review it before creating another.</p><?php endif; ?></div></div>
<?php elseif($page==='reviews'): ?>
    <div class="detail-grid"><div><h3>Customer feedback</h3><span class="rating-stars rating-large">★ <?= e($record['rating_score']) ?> <span>/ 5</span></span><blockquote class="review-quote"><?= e($record['review_comment'] ?? 'No written feedback supplied.') ?></blockquote><dl class="detail-list"><?php viewPair('Submitted',localDate($record['created_at']));viewPair('Verified booking',$record['is_verified_booking']?'Yes':'No');viewPair('Moderation',$record['moderation_status']);viewPair('Flagged',$record['is_flagged']?'Yes':'No');viewPair('Flag reason',$record['flag_reason']);if(!empty($record['moderation_reason'])) viewPair('Previous decision reason',$record['moderation_reason']); ?></dl><a class="text-link" href="<?= e(url('bookings',['id'=>$record['booking_id']])) ?>">View linked booking →</a><?php if(!empty($record['review_image_url'])): ?><p><?php viewSafeLink($record['review_image_url'],'View review image'); ?></p><?php endif; ?></div><div><h3>Moderation decision</h3><p class="section-note">Assess the content fairly. A low rating alone is not a reason to hide a review.</p><form method="post" action="<?= e($detailAction) ?>" class="stack-form"><?= viewFields('review_moderate',$recordId,$version) ?><div><label for="review-decision">Decision</label><select id="review-decision" name="decision" required><option value="">Choose a decision</option><option value="hide">Hide review</option><option value="dismiss">Keep / restore review and dismiss flag</option></select></div><?php viewReason('review-reason','Moderation reason'); ?><button class="button button-primary">Save moderation decision</button></form></div></div>
<?php elseif($page==='refunds'): ?>
    <div class="booking-summary"><div><?= badge($record['status']) ?><strong class="refund-total"><?= e(money($record['amount'])) ?></strong></div></div>
    <dl class="detail-list"><?php viewPair('Requested',localDate($record['created_at']));viewPair('Last updated',localDate($record['updated_at']));viewPair('Gateway reference',$record['gateway_reference'] ?? ($record['status']==='Processing'?'Awaiting confirmation':'Not submitted'));viewPair('Gateway state',$record['gateway_status'] ?? ($record['status']==='Processing'?'Awaiting confirmation':'Awaiting submission')); ?></dl>
    <p class="preserve-text"><?= e($record['reason']) ?></p>
    <p><a class="text-link" href="<?= e(url('bookings',['id'=>$record['booking_id']])) ?>">View booking →</a></p>
    <?php if(!empty($record['dispute_id'])): ?><p><a class="text-link" href="<?= e(url('disputes',['id'=>$record['dispute_id']])) ?>">View linked support request →</a></p><?php endif; ?>
    <?php if(($admin['role_level'] ?? '')==='super_admin' && in_array($record['status'],['Requested','Processing','Succeeded'],true)): ?>
    <form class="stack-form" method="post" action="<?= e($detailAction) ?>" <?= $record['status']==='Requested'?'data-confirm="Submit this refund to Stripe? Funds will be returned to the original payment method."':'' ?>>
    <?= viewFields('refund_process',$recordId,null) ?>
    <button class="button button-primary"><?= $record['status']==='Requested'?'Submit refund to Stripe':'Refresh refund status' ?></button>
    </form><?php endif; ?>
    <p class="field-note">Only Stripe confirmation marks a refund as successful. Bank credit can take longer. Customers can follow this refund in the linked Help Centre request.</p>
<?php elseif($page==='disputes'): ?>
    <div class="detail-grid"><div><h3><?= e($record['subject']) ?></h3><p><?= badge($record['status']) ?></p><p class="preserve-text"><?= e($record['description']) ?></p><dl class="detail-list"><?php viewPair('Role',$record['role'] ?? '—');viewPair('Opened by',$record['opened_by_name'] ?? '—');viewPair('Opened',localDate($record['created_at']));viewPair('Last updated',localDate($record['updated_at']));if($record['resolved_at']) viewPair('Resolved',localDate($record['resolved_at'])); ?></dl><?php if(!empty($record['booking_id'])): ?><a class="text-link" href="<?= e(url('bookings',['id'=>$record['booking_id']])) ?>">View related booking →</a><?php else: ?><p class="muted">General support request</p><?php endif; ?>
    <?php foreach(($record['attachment_paths'] ?? []) as $slot=>$path): ?><p><a class="text-link" href="<?= e(url('support-photo',['id'=>$recordId,'slot'=>(string)$slot]+($providerTicket?['source'=>'provider']:[]))) ?>" target="_blank" rel="noopener noreferrer">View attached photo <?= (int)$slot+1 ?></a></p><?php endforeach; ?><?php if($record['resolution']): ?><div class="info-card"><strong>Recorded resolution</strong><p class="preserve-text"><?= e($record['resolution']) ?></p></div><?php endif; ?></div><div><h3>Review & resolve</h3><?php if(in_array($record['status'],['Open','Under Review'],true)): ?><form class="stack-form" method="post" action="<?= e($detailAction) ?>"><?= viewFields($providerTicket?'provider_support_reply':'dispute_resolve',$recordId,$version) ?><div><label for="dispute-status">Decision</label><select id="dispute-status" name="status" required><option value="">Choose a decision</option><?php if($record['status']==='Open'): ?><option value="Under Review">Begin review</option><?php endif; ?><option value="Resolved">Resolve request</option><option value="Dismissed">Dismiss request</option></select></div><?php viewReason('resolution-reason','Response to requester'); ?><button class="button button-primary">Save decision</button></form><?php else: ?><div class="info-card">This request is closed.</div><?php endif; ?></div></div>
    <?php if (!$providerTicket && !empty($record['booking_id'])) require __DIR__.'/refund-payment.php'; ?>
<?php elseif($page==='payouts' && $recordId): ?>
    <div class="detail-grid">
        <div>
            <h3>Request Details</h3>
            <dl class="detail-list">
                <div class="detail-pair"><dt>Provider</dt><dd><?= e($record['provider_name'] ?? 'Unknown') ?> (<?= e(mb_substr($record['provider_id'] ?? '',0,8)) ?>)</dd></div>
                <div class="detail-pair"><dt>Amount</dt><dd><strong><?= e(money($record['amount'] ?? 0)) ?></strong></dd></div>
                <div class="detail-pair"><dt>Bank Name</dt><dd><?= e($record['bank_name'] ?? '') ?></dd></div>
                <div class="detail-pair"><dt>Account No</dt><dd><?= e($record['account_number'] ?? '') ?></dd></div>
                <div class="detail-pair"><dt>Account Name</dt><dd><?= e($record['account_holder_name'] ?? '') ?></dd></div>
                <div class="detail-pair"><dt>Requested At</dt><dd><?= e(localDate($record['created_at'],'d M Y H:i')) ?></dd></div>
                <div class="detail-pair"><dt>Status</dt><dd><?= badge($record['status'] ?? '') ?></dd></div>
            </dl>
        </div>
        <div>
            <h3>Take Action</h3>
            <?php if (strtolower($record['status'] ?? '') === 'pending'): ?>
                <form method="post" action="<?= e($detailAction) ?>" class="stack-form" style="margin-bottom: 25px;">
                    <?= viewFields('cashout_approve', $recordId) ?>
                    <button type="submit" class="button button-primary">Approve Payout</button>
                </form>
                
                <div class="section-divider"></div>
                
                <form method="post" action="<?= e($detailAction) ?>" class="stack-form">
                    <?= viewFields('cashout_reject', $recordId) ?>
                    <div>
                        <label for="reject_reason_<?= e($recordId) ?>">Reason for Rejection <span class="required">*</span></label>
                        <textarea id="reject_reason_<?= e($recordId) ?>" name="reason" required minlength="10" maxlength="1000" rows="3" placeholder="Explain your decision."></textarea>
                        <p class="field-note">10–1,000 characters · saved to audit history.</p>
                    </div>
                    <button type="submit" class="button button-danger">Reject Payout</button>
                </form>
            <?php else: ?>
                <p class="muted">This request has already been processed.</p>
            <?php endif; ?>
        </div>
    </div>
<?php endif; ?>
</div></dialog>