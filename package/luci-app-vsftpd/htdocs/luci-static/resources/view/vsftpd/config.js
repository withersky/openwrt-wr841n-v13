'use strict';
'require form';
'require rpc';
'require view';

const load_vsftpd = rpc.declare({
	object: 'luci.vsftpd',
	method: 'get_config'
});

const save_vsftpd = rpc.declare({
	object: 'luci.vsftpd',
	method: 'set_config'
});

const restart_vsftpd = rpc.declare({
	object: 'luci.vsftpd',
	method: 'restart'
});

return view.extend({
	load: function () {
		return load_vsftpd().then(function (data) {
			this.config = data.vsftpd || {};
		}.bind(this));
	},
	render: function (data) {
		let m, s, o;
		m = new form.Map('vsftpd');
		m.title = _('FTP Server (vsftpd)');
		m.description = _('Configure the vsftpd FTP server for USB storage sharing. Changes apply after clicking Save &amp; Apply.');

		s = m.section(form.TypedSection, 'vsftpd');
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Enable FTP server'));
		o.default = '0';
		o.write = true;

		o = s.option(form.Value, 'listen_port', _('Port'));
		o.datatype = 'port';
		o.placeholder = '21';
		o.default = '21';
		o.write = true;

		o = s.option(form.Flag, 'anonymous_enable', _('Anonymous access'));
		o.description = _('Allow login without a password (insecure)');
		o.default = '0';
		o.write = true;

		o = s.option(form.Flag, 'local_enable', _('Local system users'));
		o.description = _('Allow local system users to log in');
		o.default = '1';
		o.write = true;

		o = s.option(form.Flag, 'write_enable', _('Allow writing / upload'));
		o.default = '1';
		o.write = true;

		o = s.option(form.Value, 'local_root', _('Local root directory'));
		o.description = _('Directory shared over FTP (e.g. /mnt/usb)');
		o.placeholder = '/mnt/usb';
		o.write = true;

		o = s.option(form.Flag, 'check_shell', _('Check shell'));
		o.description = _('Allow users whose shell is not listed in /etc/shells');
		o.default = '0';
		o.write = true;

		o = s.option(form.Value, 'pasv_min_port', _('Passive mode min port'));
		o.description = _('Used by FTP clients in passive mode; open in firewall if needed');
		o.datatype = 'port';
		o.placeholder = '40000';
		o.write = true;

		o = s.option(form.Value, 'pasv_max_port', _('Passive mode max port'));
		o.datatype = 'port';
		o.placeholder = '40100';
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
		return save_vsftpd({ config: cfg }).then(function () {
			return restart_vsftpd();
		}).then(function () {
			return { message: _('FTP server configuration saved and service restarted.') };
		});
	},
	handleSave: null,
	handleReset: null
});
