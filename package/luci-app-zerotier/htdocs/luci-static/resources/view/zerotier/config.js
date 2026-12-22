'use strict';
'require form';
'require rpc';
'require view';

const load_status = rpc.declare({
	object: 'luci.zerotier',
	method: 'get_status'
});

const load_config = rpc.declare({
	object: 'luci.zerotier',
	method: 'get_config'
});

const save_config = rpc.declare({
	object: 'luci.zerotier',
	method: 'set_config'
});

const do_join = rpc.declare({
	object: 'luci.zerotier',
	method: 'join'
});

const do_leave = rpc.declare({
	object: 'luci.zerotier',
	method: 'leave'
});

const do_restart = rpc.declare({
	object: 'luci.zerotier',
	method: 'restart'
});

function format_networks(networks) {
	if (!networks || !length(networks)) return _('No networks joined.');
	let html = E('table', { 'class': 'table' }, [
		E('thead', {}, [
			E('tr', {}, [
				E('th', {}, _('Network ID')),
				E('th', {}, _('Name')),
				E('th', {}, _('Status'))
			])
		]),
		E('tbody', {}, networks.map(function (n) {
			return E('tr', {}, [
				E('td', {}, n.id || ''),
				E('td', {}, n.name || ''),
				E('td', {}, n.status || '')
			]);
		}))
	]);
	return E('div', {}, [
		E('h3', _('Joined networks')),
		html
	]);
}

return view.extend({
	load: function () {
		return Promise.all([
			load_status(),
			load_config()
		]).then(function (results) {
			this.status = results[0] || {};
			this.config = results[1]?.zerotier || {};
		}.bind(this));
	},
	render: function (data) {
		let m, s, o;
		m = new form.Map('zerotier');
		m.title = _('ZeroTier Tunnel');
		m.description = _('Configure and monitor the ZeroTier VPN tunnel.');

		// --- Status section ---
		s = m.section(form.SimpleSection, 'status');
		s.content = E('div', {}, [
			E('p', {}, _('Online: ') + (this.status.status?.online || _('unknown'))),
			E('p', {}, _('ZeroTier address: ') + (this.status.status?.address || '—')),
			E('p', {}, _('Version: ') + (this.status.status?.version || '—')),
			format_networks(this.status.status?.networks || [])
		]);

		// --- Configuration section ---
		s = m.section(form.TypedSection, 'zerotier');
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Enable ZeroTier'));
		o.default = '0';
		o.write = true;

		o = s.option(form.Value, 'network_id', _('Network ID to join'));
		o.description = _('16-character ZeroTier network ID (from ZeroTier Central)');
		o.placeholder = 'abcdef1234567890';
		o.write = true;

		return m.render();
	},
	handleSaveApply: function (data) {
		let cfg = {};
		for (let k in data) {
			if (data.hasOwnProperty(k) && k !== '_token') {
				cfg[k] = data[k];
			}
		}
		return save_config({ config: cfg }).then(function () {
			return do_restart();
		}).then(function () {
			let msg = _('ZeroTier configuration saved and service restarted.');
			if (data.network_id) {
				return do_join({ id: data.network_id }).then(function () {
					return { message: msg + ' ' + _('Join requested for network ') + data.network_id + '.' };
				});
			}
			return { message: msg };
		});
	},
	handleSave: null,
	handleReset: null
});
