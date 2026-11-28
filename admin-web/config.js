// Konfigurasi Global Supabase & API untuk Admin Dashboard Magelang Ekspres
(function() {
  const SUPABASE_URL = "https://dcxvcnfucvaolilvfaem.supabase.co";
  const SUPABASE_ANON_KEY = "sb_publishable_D1m-9Pdbj3P5MOzxKPvheA_vy4eySXF";

  const pathSegments = window.location.pathname.split('/').filter(Boolean);
  let subDirPrefix = '';
  if (pathSegments.length > 0 && pathSegments[0] !== 'portal-web' && pathSegments[0] !== 'mobile-web' && pathSegments[0] !== 'admin-web' && pathSegments[0] !== 'api') {
    subDirPrefix = '/' + pathSegments[0];
  }

  const host = (window.location.hostname && window.location.hostname !== '' && window.location.hostname !== 'localhost' && window.location.hostname !== '127.0.0.1')
    ? window.location.hostname
    : '192.168.1.9';

  const defaultApi = (window.location.port === '8080')
    ? window.location.origin + '/api'
    : subDirPrefix
      ? window.location.origin + subDirPrefix + '/backend/public/index.php/api'
      : 'http://' + host + ':8080/api';

  window.APP_CONFIG = {
    API_BASE_URL: defaultApi,
    SUBDIR_PREFIX: subDirPrefix,
    DEVICE_IP: '192.168.1.9',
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
