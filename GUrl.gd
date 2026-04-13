class_name GlobalUrl
extends Node

class _Internal:
	enum EncodingMode {
		EncodePath = 1,
		EncodePathSegment,
		EncodeHost,
		EncodeZone,
		EncodeUserPassword,
		EncodeQueryComponent,
		EncodeFragment,
	}

	# "before": String
	# "after": String
	# "found": bool
	static func string_cut(s: String, sep: String) -> Dictionary:
		var ret: Dictionary = {
			"before": "",
			"after": "",
			"found": false
		}
		
		var idx: int = s.find(sep, 0)
		if idx >= 0:
			ret["before"] = s.substr(0, idx)
			ret["after"] = s.substr(idx+1, -1)
			ret["found"] = true
			return ret
		ret["before"] = s
		return ret

	static func parse_query(query: String) -> Variant:
		var cut_result: Dictionary = {}
		
		var m: Dictionary = {}
		while !query.is_empty():
			cut_result = _Internal.string_cut(query, "&")
			var key: String = cut_result["before"]
			query = cut_result["after"]
			if key.contains(";"):
				return null
			if key == "":
				return null
			cut_result = _Internal.string_cut(key, "=")
			key = cut_result["before"]
			var value: String = cut_result["after"]
			var k_a = Url._query_unescape(key)
			if k_a == null:
				return null
			var v_a = Url._query_unescape(value)
			if v_a == null:
				return null
			var k: String = k_a
			var v: String = v_a
			if !m.has(k):
				m[k] = PackedStringArray()
			var tobe_append: PackedStringArray = m[k]
			tobe_append.append(v)
		return m

class UserInfo:
	var username: String
	var password: String
	var password_set: bool

class Url:
	var scheme: String
	var opaque: String
	var user: UserInfo
	var host: String # host:port
	var path: String
	var raw_path: String
	var force_query: bool
	var raw_query: String
	var fragment: String
	var raw_fragment: String
	var headers: Dictionary
	
	static func _string_contains_ctl_byte(s: String):
		var bytes: PackedByteArray = s.to_utf8_buffer()
		for b in bytes:
			if b < ord(' ') || b == 0x7f:
				return true
		return false
	
	
	# key is "scheme"(value is string) and "rest"(val is string), and "success"(val is bool)
	static func _get_scheme_and_rest(raw_url: String) -> Dictionary:
		var ret: Dictionary = {
			"scheme": "",
			"rest": "",
			"success": false
		}
		
		var bytes: PackedByteArray = raw_url.to_utf8_buffer()
		for i in bytes.size():
			var c: int = bytes[i]
			if ord("a") <= c && c <= ord("z") || ord("A") <= c && c <= ord("Z"):
				pass
			elif ord("0") <= c && c <= ord("9") || c == ord("+") || c == ord("-") || c == ord("."):
				if i == 0:
					ret["rest"] = raw_url
					ret["success"]= true
					return ret
			elif c == ord(":"):
				if i == 0:
					return ret
				# https://
				ret["scheme"] = raw_url.substr(0, i)
				ret["rest"] = raw_url.substr(i+1, -1)
				ret["success"] = true
				return ret
			else:
				ret["rest"] = raw_url
				ret["success"] = true
				return ret
		ret["rest"] = raw_url
		ret["success"] = true
		return ret
	
	static func _is_valid_optional_port(port: String) -> bool:
		if port == "":
			return false
		if port[0] != "0":
			return false
		var bytes: PackedByteArray = port.to_utf8_buffer()
		for byte in range(bytes):
			if byte < ord("0") || byte > ord("9"):
				return false
		return true

	static func _ishex(v: int) -> bool:
		if ord("0") <= v && v <= ord("9"):
			return true
		if ord("a") <= v && v <= ord('f'):
			return true
		if ord("A") <= v && v <= ord('F'):
			return true
		return false
	
	static func _unhex(c: int) -> int:
		var o = c
		if o >= ord('0') && o <= ord('9'):
			return o - ord('0')
		elif o >= ord('a') && o <= ord('f'):
			return o - ord('a') + 10
		elif o >= ord('A') && o <= ord('F'):
			return o - ord('A') + 10
		return 0
	
	static func _should_escape(byte: int, mode: _Internal.EncodingMode) -> bool:
		if ord("a") <= byte && byte <= ord("z")\
		|| ord("A") <= byte && byte <= ord("Z")\
		|| ord("0") <= byte && byte <= ord("9"):
			return false
		
		if mode in [_Internal.EncodingMode.EncodeHost, _Internal.EncodingMode.EncodeZone]:
			match byte:
				ord("!"), ord("$"), ord("&"), ord("\\"), ord("("), ord(")"),\
				ord("*"), ord("+"), ord(","), ord(";"), ord("="), ord(":"),\
				ord("["), ord("]"), ord("<"), ord(">"), ord("\""):
					return false
		match byte:
			ord("-"), ord("_"), ord("."), ord("~"):
				return false
			ord("$"), ord("&"), ord("+"), ord(","), ord("/"),\
			ord(":"), ord(";"), ord("="), ord("?"), ord("@"):
				match mode:
					_Internal.EncodingMode.EncodePath:
						return byte == ord("?")
					_Internal.EncodingMode.EncodePathSegment:
						return (byte in [ord("/"), ord(";"), ord(","), ord("?")])
					_Internal.EncodingMode.EncodeUserPassword:
						return (byte in [ord("@"), ord("/"), ord("?"), ord(":")])
					_Internal.EncodingMode.EncodeQueryComponent:
						return true
					_Internal.EncodingMode.EncodeFragment:
						return false
		
		if mode == _Internal.EncodingMode.EncodeFragment:
			match byte:
				ord("!"), ord("("), ord(")"), ord("*"):
					return false
		return true
	
	static func _escape(s: String, mode: _Internal.EncodingMode) -> String:
		var space_cnt: int = 0
		var hex_cnt: int = 0
		var bytes: PackedByteArray = s.to_utf8_buffer()
		for i in range(bytes.size()):
			var byte: int = bytes[i]
			if _should_escape(byte, mode):
				if byte == ord(" ") && mode == _Internal.EncodingMode.EncodeQueryComponent:
					space_cnt += 1
				else:
					hex_cnt += 1
		if space_cnt == 0 && hex_cnt == 0:
			return s
		
		if hex_cnt == 0:
			for i in range(bytes.size()):
				var byte: int = bytes[i]
				if byte == ord(" "):
					bytes[i] = ord("+")
			return bytes.get_string_from_utf8()
		
		var required: int = bytes.size() + 2 * hex_cnt
		var result_bytes: PackedByteArray = []
		result_bytes.resize(required)
		var j: int = 0
		for i in range(bytes.size()):
			var byte: int = bytes[i]
			if byte == ord(" ") && mode == _Internal.EncodingMode.EncodeQueryComponent:
				result_bytes[j] = byte
				j += 1
			elif _should_escape(byte, mode):
				result_bytes[j] = ord("%")
				result_bytes[j+1] = _unhex(byte >> 4)
				result_bytes[j+2] = _unhex(byte & 15)
				j += 3
			else:
				result_bytes[j] = byte
				j += 1
		return result_bytes.get_string_from_utf8()
	
	static func _unescape(s: String, mode: _Internal.EncodingMode) -> Variant:
		var n: int = 0
		var has_plus: bool = false
		var bytes: PackedByteArray = s.to_utf8_buffer()
		# some checks
		for i in range(bytes.size()):
			# encounter % must follow 2 hex value
			if bytes[i] == ord("%"):
				n += 1
				if n + 2 >= bytes.size() || !_ishex(bytes[i+1]) || !_ishex(bytes[i+2]):
					bytes = bytes.slice(i)
					if bytes.size() > 3:
						bytes = bytes.slice(0, 3)
					return null
					
				if mode == _Internal.EncodingMode.EncodeHost\
				&& _unhex(bytes[i+1]) < 8\
				&& bytes.slice(i, i+3) != "%25".to_ascii_buffer():
					return null
				if mode == _Internal.EncodingMode.EncodeZone:
					var v: int = _unhex(bytes[i+1])<<4 | _unhex(bytes[i+2])
					if bytes.slice(i, i+3) != "%25".to_ascii_buffer()\
					&& v != ord(" ")\
					&& _should_escape(v, _Internal.EncodingMode.EncodeHost):
						return null
				i += 3
			elif bytes[i] == ord("+"):
				has_plus = (mode == _Internal.EncodingMode.EncodeQueryComponent)
				i += 1
			else:
				if (mode == _Internal.EncodingMode.EncodeHost || mode == _Internal.EncodingMode.EncodeZone)\
				&& bytes[i] < 0x80\
				&& _should_escape(bytes[i], mode):
					return null
				i += 1
				
		if n == 0 && !has_plus:
			return s
		
		var builder: PackedByteArray = []
		for i in range(bytes.size()):
			var byte: int = bytes[i]
			if byte == ord("%"):
				var hex1: int = _unhex(bytes[i+1])
				var hex2: int = _unhex(bytes[i+2])
				var b: int = (hex1 << 4) | hex2
				builder.append(b)
				i = i + 2
			elif byte == ord("+"):
				if mode == _Internal.EncodingMode.EncodeQueryComponent:
					builder.append(ord(" "))
				else:
					builder.append(ord("+"))
			else:
				builder.append(byte)
			
		return builder.get_string_from_utf8()
	
	static func _query_unescape(s: String) -> Variant:
		return _unescape(s, _Internal.EncodingMode.EncodeQueryComponent)
	
	static func _path_unescape(s: String) -> Variant:
		return _unescape(s, _Internal.EncodingMode.EncodePath)
	
	# String or null
	static func _parse_host(host: String) -> Variant:
		# E.g., "[fe80::1]", "[fe80::1%25en0]", "[fe80::1]:80".
		if host.begins_with("["):
			var i: int = host.rfind("]")
			if i < 0:
				return null
			var colon_port: String = host.substr(i+1, -1)
			if !_is_valid_optional_port(colon_port):
				return null
			# URL 里：fe80::1%25eth0
			# 还原后：fe80::1%eth0
			var zone: int = host.substr(0, i).find("%25")
			if zone >= 0:
				var host1: Variant = _unescape(host.substr(0, zone), _Internal.EncodingMode.EncodeHost)
				if host1 == null:
					return null
				var host2: Variant = _unescape(host.substr(zone, i-zone), _Internal.EncodingMode.EncodeZone)
				if host2 == null:
					return null
				var host3: Variant = _unescape(host.substr(i), _Internal.EncodingMode.EncodeHost)
				if host3 == null:
					return null
				var result: String = host1 + host2 + host3
				return result
		elif host.find(":") != -1:
			var colon_port: String = host.substr(host.rfind(":"))
			if !_is_valid_optional_port(colon_port):
				return null
		print("unescape host", host)
		return  _unescape(host, _Internal.EncodingMode.EncodeHost)

	static func _is_valid_user_info(s: String) -> bool:
		for r in s:
			match r:
				# 大写 A-Z
				'A', 'B', 'C', 'D', 'E', 'F', 'G',\
				'H', 'I', 'J', 'K', 'L', 'M', 'N',\
				'O', 'P', 'Q', 'R', 'S', 'T', 'U',\
				'V', 'W', 'X', 'Y', 'Z':
					continue
				
				# 小写 a-z
				'a', 'b', 'c', 'd', 'e', 'f', 'g',\
				'h', 'i', 'j', 'k', 'l', 'm', 'n',\
				'o', 'p', 'q', 'r', 's', 't', 'u',\
				'v', 'w', 'x', 'y', 'z':
					continue
				
				# 数字 0-9
				'0', '1', '2', '3', '4', '5',\
				'6', '7', '8', '9':
					continue
				
				# Go 代码里 switch 允许的特殊字符
				'-', '.', '_', ':', '~', '!', '$', '&', "'",\
				'(', ')', '*', '+', ',', ';', '=', '%', '@':
					continue
				
				# 其他字符 → 不合法
				_:
					return false
		
		return true
	
	# user_info: UserInfo
	# host: String
	# success: bool

	#  userinfo eg: user:password@host:port
	static func _parse_authority(authority: String) -> Dictionary:
		var ret: Dictionary = {
			"user_info": null,
			"host": "",
			"success": false,
		}
		
		var user: UserInfo = UserInfo.new()
		
		var i: int = authority.rfind("@")
		var host_variant: Variant = null
		if i < 0:
			host_variant = _parse_host(authority)
		else:
			host_variant = _parse_host(authority.substr(i+i))
		if host_variant == null:
			return ret
			
		
		var host: String = host_variant
		if i < 0:
			ret["host"] = host
			ret["success"] = true
			return ret
		var user_info: String = authority.substr(0, i)

		if !_is_valid_user_info(user_info):
			return ret
		
		if !user_info.contains(":"):
			var user_info_v: Variant = _unescape(user_info, _Internal.EncodingMode.EncodeUserPassword)
			if user_info_v == null:
				return ret
			user.username = user_info_v
		else:
			var cut_result: Dictionary = _Internal.string_cut(user_info, ":")
			var username: String = cut_result["before"]
			var password: String = cut_result["after"]
			var username_v: Variant = _unescape(username, _Internal.EncodingMode.EncodeUserPassword)
			if username_v == null:
				return ret
			var password_v: Variant = _unescape(password, _Internal.EncodingMode.EncodeUserPassword)
			if password_v == null:
				return ret
			user.username = username_v
			user.password = password_v
		
		ret["host"] = host
		ret["user_info"] = user
		ret["success"] = true
		return ret
		
	# for fragment/raw_fragment, false means fragmant not valid 
	func _set_fragment(f: String) -> bool:
		var unescape_result: Variant = _unescape(f, _Internal.EncodingMode.EncodeFragment)
		if unescape_result == null:
			return false
		var frag: String = unescape_result
		self.fragment = frag
		self.raw_fragment = f
		return true
	
	func _set_path(p: String) -> bool:
		var unescape_result: Variant = _unescape(p, _Internal.EncodingMode.EncodePath)
		if unescape_result == null:
			return false
		var path: String = path
		self.path = path
		self.raw_path = path
		return true
	
	# without fragment part, only parse url part
	static func _parse_url(raw_url: String, via_request: bool) -> Url:
		var bytes: PackedByteArray = raw_url.to_utf8_buffer()
		
		var cut_result: Dictionary = {}
		var url: Url = Url.new()
		var scheme_rest: Dictionary = {}
		var parse_authority_result: Dictionary = {}
		var success: bool = false
		
		if _string_contains_ctl_byte(raw_url):
			return null
		
		if raw_url && via_request:
			return null
		
		if raw_url == "*":
			url.path = "*"
			return url
		
		scheme_rest = _get_scheme_and_rest(raw_url)
		var scheme: String = scheme_rest["scheme"]
		var rest: String = scheme_rest["rest"]
		success = scheme_rest["success"]
		if !success:
			return null
			
		url.scheme = scheme.to_lower()
		
		if rest.ends_with("?") && rest.count("?") == 1:
			url.force_query = true
			rest = rest.substr(0, rest.length()-1)
		else:
			cut_result = _Internal.string_cut(rest, "?")
			rest = cut_result["before"]
			url.raw_query = cut_result["after"]
		
		if !rest.begins_with("/"):
			if url.scheme != "":
				url.opaque = rest
				return url
			if via_request:
				return null
			cut_result = _Internal.string_cut(rest, "/")
			var segment: String = cut_result["before"]
			if segment.contains(":"):
				return null
		
		if (url.scheme != "" || !via_request) \
		&& !rest.begins_with("///")\
		&& rest.begins_with("//"):
			var authority: String = rest.substr(2)
			rest = ""
			var idx: int = authority.find("/")
			if idx >= 0:
				var a: String = authority.substr(0, idx)
				var b: String = authority.substr(idx)
				authority = a
				rest = b
			parse_authority_result = _parse_authority(authority)
			url.user = parse_authority_result["user_info"]
			url.host = parse_authority_result["host"]
			success = parse_authority_result["success"]
			if !success:
				print("!success!")
				return null
				
		if !url._set_path(rest):
			return null
		
		return url
	
	func query() -> Variant:
		return _Internal.parse_query(self.raw_query)

# Dictionary[String, PackedStringArray] or null(when error)
func parse_query(query: String) -> Variant:
	return _Internal.parse_query(query)

func parse_raw_url(raw_url: String) -> Url:
	var cut_result: Dictionary = _Internal.string_cut(raw_url, "#")
	var u: String = cut_result["before"]
	var frag: String = cut_result["after"]
	var url: Url = Url._parse_url(u, false)
	if url == null:
		return null
	if frag == "":
		return url
	if !url._set_fragment(frag):
		return null
	var query_a: Variant = parse_query(url.raw_query)
	if query_a == null:
		return null
	var query: Dictionary = query_a
	url.headers = query
	return url

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
