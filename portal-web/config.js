// Konfigurasi Global Supabase & API untuk Portal Web Magelang Ekspres
(function() {
  const SUPABASE_URL = "https://dcxvcnfucvaolilvfaem.supabase.co";
  const SUPABASE_ANON_KEY = "sb_publishable_D1m-9Pdbj3P5MOzxKPvheA_vy4eySXF";

  // Deteksi otomatis folder subdirektori (misal: /magelang-expres-main, /magelang_expres)
  const pathSegments = window.location.pathname.split('/').filter(Boolean);
  let subDirPrefix = '';
  if (pathSegments.length > 0 && pathSegments[0] !== 'portal-web' && pathSegments[0] !== 'mobile-web' && pathSegments[0] !== 'admin-web' && pathSegments[0] !== 'api') {
    subDirPrefix = '/' + pathSegments[0];
  }

  const host = (window.location.hostname && window.location.hostname !== '' && window.location.hostname !== 'localhost' && window.location.hostname !== '127.0.0.1')
    ? window.location.hostname
    : '192.168.1.9';

  let defaultApi = '';
  if (window.location.port === '8080') {
    defaultApi = window.location.origin + '/api';
  } else if (subDirPrefix) {
    defaultApi = window.location.origin + subDirPrefix + '/backend/public/index.php/api';
  } else if (window.location.protocol === 'http:' || window.location.protocol === 'https:') {
    defaultApi = window.location.origin + '/api';
  } else {
    defaultApi = 'http://' + host + ':8080/api';
  }

  window.APP_CONFIG = {
    API_BASE_URL: defaultApi,
    DEVICE_IP: '192.168.1.9',
    SUBDIR_PREFIX: subDirPrefix,
    SUPABASE_URL: SUPABASE_URL,
    SUPABASE_ANON_KEY: SUPABASE_ANON_KEY,
    SUPABASE_PUBLISHABLE_KEY: SUPABASE_ANON_KEY
  };

  if (window.supabase && typeof window.supabase.createClient === 'function') {
    try {
      window.supabaseClient = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);
      window.supabaseInstance = window.supabaseClient;
    } catch (e) {
      console.warn("Supabase initialization error:", e);
    }
  }
})();
