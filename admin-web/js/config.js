(function() {
  const pathSegments = window.location.pathname.split('/').filter(Boolean);
  let subDirPrefix = '';
  if (pathSegments.length > 0 && pathSegments[0] !== 'portal-web' && pathSegments[0] !== 'mobile-web' && pathSegments[0] !== 'admin-web' && pathSegments[0] !== 'api') {
    subDirPrefix = '/' + pathSegments[0];
  }

  let defaultApi = '';
  if (window.location.port === '8080') {
    defaultApi = window.location.origin + '/api';
  } else if (subDirPrefix) {
    defaultApi = window.location.origin + subDirPrefix + '/backend/public/index.php/api';
  } else {
    defaultApi = window.location.origin + '/api';
  }

  const SUPABASE_URL = "https://dcxvcnfucvaolilvfaem.supabase.co";
  const SUPABASE_ANON_KEY = "sb_publishable_D1m-9Pdbj3P5MOzxKPvheA_vy4eySXF";

  window.ADMIN_CONFIG = {
    API_BASE_URL: defaultApi,
    SUBDIR_PREFIX: subDirPrefix,
    SUPABASE_URL: SUPABASE_URL,
    SUPABASE_PUBLISHABLE_KEY: SUPABASE_ANON_KEY,
    SUPABASE_ANON_KEY: SUPABASE_ANON_KEY,
    SUPABASE_KEY: SUPABASE_ANON_KEY
  };

  if (window.supabase && typeof window.supabase.createClient === 'function') {
    try {
      window.supabaseClient = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);
      window.supabaseInstance = window.supabaseClient;
    } catch (e) {
      console.warn("Inisialisasi Supabase client gagal:", e);
    }
  }
})();
