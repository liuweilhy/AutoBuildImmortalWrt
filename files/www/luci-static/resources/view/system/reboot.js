'use strict';
'require view';
'require rpc';
'require ui';
'require uci';
'require fs';

var callReboot = rpc.declare({
	object: 'system',
	method: 'reboot',
	expect: { result: 0 }
});

return view.extend({
	load: function() {
		return Promise.all([
			uci.changes(),
			L.resolveDefault(fs.stat('/sbin/poweroff'), null)
		]);
	},

	render: function(data) {
		var changes = data[0];
		var poweroffSupported = data[1] != null;
		var body = E([
			E('h2', _('Reboot')),
			E('p', {}, _('Reboots the operating system of your device'))
		]);

		for (var config in (changes || {})) {
			body.appendChild(E('p', { 'class': 'alert-message warning' },
				_('Warning: There are unsaved changes that will get lost on reboot!')));
			break;
		}

		body.appendChild(E('hr'));
		body.appendChild(E('button', {
			'class': 'cbi-button cbi-button-action important',
			'click': ui.createHandlerFn(this, 'handleReboot')
		}, _('Perform reboot')));

		body.appendChild(E('h2', { 'style': 'margin-top: 2em' }, '关机'));
		body.appendChild(E('p', {}, '关闭操作系统电源（需设备支持 ACPI 关机，否则可能重启）'));
		body.appendChild(E('hr'));

		if (poweroffSupported) {
			body.appendChild(E('button', {
				'class': 'cbi-button cbi-button-action important',
				'click': ui.createHandlerFn(this, 'handlePowerOff')
			}, '关机'));
		} else {
			body.appendChild(E('p', { 'class': 'alert-message warning' },
				'警告：未找到 /sbin/poweroff，此系统不支持关机功能。'));
		}

		return body;
	},

	handlePowerOff: function() {
		ui.showModal('确认关机', [
			E('p', {}, '确定要关闭设备电源吗？关机后设备不会自动恢复连接，需要重新通电或按电源键开机。'),
			E('div', { 'class': 'right' }, [
				E('button', {
					'class': 'btn',
					'click': ui.hideModal
				}, '取消'),
				' ',
				E('button', {
					'class': 'btn cbi-button cbi-button-negative important',
					'click': ui.createHandlerFn(this, 'callPowerOff')
				}, '确认关机')
			])
		]);
	},

	callPowerOff: function() {
		ui.showModal('正在关机…', [
			E('p', { 'class': 'spinning' }, '正在关闭系统电源，请勿强行断电。')
		]);

		// 先让浏览器渲染提示框，再触发关机，避免 poweroff 中断连接导致回调无法执行
		window.setTimeout(function() {
			fs.exec('/sbin/poweroff').catch(function(e) {
				ui.hideModal();
				ui.addNotification(null, E('p', e.message));
			});
		}, 500);
	},

	handleReboot: function(ev) {
		return callReboot().then(function(res) {
			if (res != 0) {
				L.ui.addNotification(null, E('p', _('The reboot command failed with code %d').format(res)));
				L.raise('Error', 'Reboot failed');
			}

			L.ui.showModal(_('Rebooting…'), [
				E('p', { 'class': 'spinning' }, _('Waiting for device...'))
			]);

			window.setTimeout(function() {
				L.ui.showModal(_('Rebooting…'), [
					E('p', { 'class': 'spinning alert-message warning' },
						_('Device unreachable! Still waiting for device...'))
				]);
			}, 150000);

			L.ui.awaitReconnect();
		})
		.catch(function(e) { L.ui.addNotification(null, E('p', e.message)) });
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
