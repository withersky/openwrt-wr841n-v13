'use strict';
'require form';
'require uci';
'require view';

return view.extend({
	load: function () {
		return uci.load('vsftpd');
	},

	render: function () {
		let m, s, o;

		m = new form.Map('vsftpd', _('FTP Server'),
			_('Configure the vsftpd FTP server. Changes are written to UCI and applied by /etc/init.d/vsftpd.'));

		s = m.section(form.NamedSection, 'global', 'global');
		s.addremove = false;
		s.anonymous = true;

		o = s.option(form.Flag, 'disabled', _('Enable FTP server'));
		o.enabled = '0';
		o.disabled = '1';
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.Flag, 'listen', _('Enable IPv4 listener'));
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.Value, 'listen_port', _('Listen port'));
		o.datatype = 'port';
		o.placeholder = '21';
		o.default = '21';
		o.depends('listen', '1');

		o = s.option(form.Flag, 'listen_ipv6', _('Enable IPv6 listener'));
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.Flag, 'local_enable', _('Allow local system users'));
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.Value, 'local_root', _('Local root directory'),
			_('Directory shared with local users, e.g. /mnt/usb'));
		o.datatype = 'directory';
		o.placeholder = '/mnt/usb';

		o = s.option(form.Flag, 'write_enable', _('Allow writing / upload'));
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.Value, 'local_umask', _('Local file umask'));
		o.placeholder = '022';
		o.default = '022';

		o = s.option(form.Flag, 'check_shell', _('Check shell'));
		o.description = _('Require the user shell to be listed in /etc/shells');
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.Value, 'pasv_min_port', _('Passive mode min port'),
			_('Port range used by FTP clients in passive mode; open it in the firewall if needed'));
		o.datatype = 'port';
		o.placeholder = '40000';

		o = s.option(form.Value, 'pasv_max_port', _('Passive mode max port'));
		o.datatype = 'port';
		o.placeholder = '40100';

		o = s.option(form.Flag, 'anonymous_enable', _('Anonymous access'),
			_('Allow login without a password (insecure)'));
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.Value, 'anon_root', _('Anonymous root directory'));
		o.datatype = 'directory';
		o.placeholder = '/mnt/usb';
		o.depends('anonymous_enable', '1');

		o = s.option(form.Value, 'ftpd_banner', _('FTP banner'));

		o = s.option(form.Flag, 'dirmessage_enable', _('Directory messages'));
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.Flag, 'syslog_enable', _('Log to syslog'));
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.Flag, 'xferlog_enable', _('Enable transfer log'));
		o.default = '0';
		o.rmempty = false;

		o = s.option(form.Value, 'xferlog_file', _('Transfer log file'));
		o.placeholder = '/var/log/vsftpd.log';
		o.depends('xferlog_enable', '1');

		return m.render();
	}
});
