import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'core/config/ambiente.dart';
import 'core/compartir/compartir_archivo.dart';
import 'core/config/app_config.dart';
import 'core/logger_seguro.dart';
import 'core/navegacion_raiz.dart';
import 'core/push/firebase_push_service.dart';
import 'core/push/push_service.dart';
import 'core/sesion/cliente_con_sesion.dart';
import 'core/storage/secure_storage_service.dart';
import 'features/alumnos/data/datasources/http_alumnos_data_source.dart';
import 'features/alumnos/data/repositories/alumnos_repository_impl.dart';
import 'features/alumnos/domain/repositories/alumnos_repository.dart';
import 'features/auth/data/datasources/http_auth_data_source.dart';
import 'features/auth/data/repositories/auth_repository_impl.dart';
import 'features/auth/domain/repositories/auth_repository.dart';
import 'features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'features/auth/domain/usecases/login_usecase.dart';
import 'features/auth/domain/usecases/restore_session_usecase.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/auth/presentation/widgets/vigilante_sesion.dart';
import 'features/auth/data/local/registro_actividad.dart';
import 'features/auth/presentation/screens/home_screen.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/auth/presentation/screens/splash_screen.dart';
import 'features/auth/presentation/sesion_de_alumno.dart';
import 'features/equipos/data/datasources/http_equipos_data_source.dart';
import 'features/equipos/data/repositories/equipos_repository_impl.dart';
import 'features/equipos/domain/repositories/equipos_repository.dart';
import 'features/estadisticas/data/datasources/http_estadisticas_data_source.dart';
import 'features/exportacion/data/http_exportacion_repository.dart';
import 'features/exportacion/domain/repositories/exportacion_repository.dart';
import 'features/estadisticas/data/repositories/estadisticas_repository_impl.dart';
import 'features/estadisticas/domain/repositories/estadisticas_repository.dart';
import 'features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'features/notificaciones/data/http_notificaciones_repository.dart';
import 'features/notificaciones/data/permiso_notificaciones_local.dart';
import 'features/notificaciones/domain/notificaciones_repository.dart';
import 'features/notificaciones/presentation/coordinador_push.dart';
import 'features/incidencias/data/repositories/incidencias_repository_impl.dart';
import 'features/incidencias/data/repositories/supervision_repository_impl.dart';
import 'features/incidencias/domain/repositories/incidencias_repository.dart';
import 'features/incidencias/domain/repositories/supervision_repository.dart';
import 'features/usos/data/datasources/http_usos_data_source.dart';
import 'features/usos/data/datasources/local/cola_usos_local_data_source.dart';
import 'features/usos/data/repositories/cola_usos_pendientes_repository_impl.dart';
import 'features/usos/data/repositories/historial_uso_repository_impl.dart';
import 'features/usos/data/repositories/usos_repository_impl.dart';
import 'features/usos/domain/repositories/cola_usos_pendientes_repository.dart';
import 'features/usos/domain/repositories/historial_uso_repository.dart';
import 'features/usos/domain/repositories/usos_repository.dart';
import 'features/usos/domain/usecases/sincronizar_usos_pendientes_usecase.dart';
import 'features/usos/presentation/providers/cambios_de_uso.dart';
import 'features/usos/presentation/providers/sincronizacion_usos_provider.dart';
import 'features/usuarios/data/datasources/http_usuarios_data_source.dart';
import 'features/usuarios/data/repositories/usuarios_repository_impl.dart';
import 'features/usuarios/domain/repositories/usuarios_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // HU-AL-09 y HU-ST-08: sin google-services.json la app funciona sin push.
  final pushService = await FirebasePushService.iniciar();

  // Issue #35: resuelve el ambiente y la URL base (falla aquí si son
  // inválidos) y deja una sola línea de arranque.
  LoggerSeguro().info(
    'Ambiente: ${Ambiente.actual.nombre} · API: ${AppConfig.apiBaseUrl}',
  );

  // Ensamblado de dependencias.
  final storage = SecureStorageService();

  final remoteDataSource = HttpAuthDataSource(
    baseUrl: AppConfig.apiBaseUrl,
    client: http.Client(),
  );

  final authRepository = AuthRepositoryImpl(
    remote: remoteDataSource,
    storage: storage,
  );

  // HU-GEN-02: un solo cliente para las peticiones con sesión; un 401 (token
  // vencido o revocado) cierra la sesión.
  final clienteSesion = ClienteConSesion();

  final usuariosRepository = UsuariosRepositoryImpl(
    HttpUsuariosDataSource(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: storage.readAccessToken,
      client: clienteSesion,
    ),
  );

  // HU-AD-04: alta de equipos de cómputo.
  final equiposRepository = EquiposRepositoryImpl(
    HttpEquiposDataSource(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: storage.readAccessToken,
      client: clienteSesion,
    ),
  );

  // HU-AD-12: alta, baja lógica y conservación del historial de alumnos.
  final alumnosRepository = AlumnosRepositoryImpl(
    HttpAlumnosDataSource(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: storage.readAccessToken,
      client: clienteSesion,
    ),
  );

  // HU-AL-03: registro del uso de un equipo; HU-AD-08: su historial.
  final usosDataSource = HttpUsosDataSource(
    baseUrl: AppConfig.apiBaseUrl,
    tokenProvider: storage.readAccessToken,
    client: clienteSesion,
  );
  final usosRepository = UsosRepositoryImpl(usosDataSource);
  final historialUsoRepository = HistorialUsoRepositoryImpl(usosDataSource);

  // HU-AL-06: reporte de incidencias del alumno; HU-AD-09: supervisión.
  final incidenciasDataSource = HttpIncidenciasDataSource(
    baseUrl: AppConfig.apiBaseUrl,
    tokenProvider: storage.readAccessToken,
    client: clienteSesion,
  );
  final incidenciasRepository = IncidenciasRepositoryImpl(
    incidenciasDataSource,
  );
  final supervisionRepository = SupervisionRepositoryImpl(
    incidenciasDataSource,
  );
  // HU-AD-11: exportación a PDF o CSV.
  final exportacionRepository = HttpExportacionRepository(
    baseUrl: AppConfig.apiBaseUrl,
    tokenProvider: storage.readAccessToken,
    client: clienteSesion,
  );
  // HU-AD-10: estadísticas del administrador.
  final estadisticasRepository = EstadisticasRepositoryImpl(
    HttpEstadisticasDataSource(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: storage.readAccessToken,
      client: clienteSesion,
    ),
  );

  // HU-AL-09 y HU-ST-08: el teléfono que recibe las notificaciones.
  final notificacionesRepository = HttpNotificacionesRepository(
    baseUrl: AppConfig.apiBaseUrl,
    tokenProvider: storage.readAccessToken,
    client: clienteSesion,
  );

  // HU-AL-03: cola local para registros sin conexión.
  final colaUsosPendientes = ColaUsosPendientesRepositoryImpl(
    SharedPreferencesColaUsosLocalDataSource(),
  );

  runApp(
    SceiQrApp(
      authRepository: authRepository,
      usuariosRepository: usuariosRepository,
      equiposRepository: equiposRepository,
      alumnosRepository: alumnosRepository,
      usosRepository: usosRepository,
      historialUsoRepository: historialUsoRepository,
      incidenciasRepository: incidenciasRepository,
      supervisionRepository: supervisionRepository,
      estadisticasRepository: estadisticasRepository,
      exportacionRepository: exportacionRepository,
      colaUsosPendientes: colaUsosPendientes,
      pushService: pushService,
      notificacionesRepository: notificacionesRepository,
      clienteSesion: clienteSesion,
    ),
  );
}

class SceiQrApp extends StatelessWidget {
  const SceiQrApp({
    super.key,
    required this.authRepository,
    required this.usuariosRepository,
    required this.equiposRepository,
    required this.alumnosRepository,
    required this.usosRepository,
    required this.historialUsoRepository,
    required this.incidenciasRepository,
    required this.supervisionRepository,
    required this.estadisticasRepository,
    required this.exportacionRepository,
    this.compartirArchivo = const SharePlusCompartirArchivo(),
    required this.colaUsosPendientes,
    this.ambiente,
    this.pushService = const PushDesactivado(),
    this.notificacionesRepository,
    this.permisoNotificaciones = const PermisoNotificacionesLocal(),
    this.clienteSesion,
    this.registroActividad = const RegistroActividadLocal(),
  });

  final AuthRepository authRepository;
  final UsuariosRepository usuariosRepository;
  final EquiposRepository equiposRepository;
  final AlumnosRepository alumnosRepository;
  final UsosRepository usosRepository;
  final HistorialUsoRepository historialUsoRepository;
  final IncidenciasRepository incidenciasRepository;
  final SupervisionRepository supervisionRepository;
  final EstadisticasRepository estadisticasRepository;
  final ExportacionRepository exportacionRepository;
  final CompartirArchivo compartirArchivo;
  final ColaUsosPendientesRepository colaUsosPendientes;

  /// Ambiente para el banner; por defecto [Ambiente.actual].
  final Ambiente? ambiente;

  /// HU-AL-09 y HU-ST-08. Sin [notificacionesRepository] no hay push.
  final PushService pushService;
  final NotificacionesRepository? notificacionesRepository;
  final PermisoNotificaciones permisoNotificaciones;

  /// HU-GEN-02: su 401 cierra la sesión; [registroActividad] guarda el último
  /// uso para el cierre por inactividad.
  final ClienteConSesion? clienteSesion;
  final RegistroActividad registroActividad;

  @override
  Widget build(BuildContext context) {
    final ambienteApp = ambiente ?? Ambiente.actual;
    final esquema = ColorScheme.fromSeed(seedColor: Colors.deepPurple);

    return MultiProvider(
      providers: [
        Provider<AuthRepository>.value(value: authRepository),
        Provider<UsuariosRepository>.value(value: usuariosRepository),
        Provider<EquiposRepository>.value(value: equiposRepository),
        Provider<AlumnosRepository>.value(value: alumnosRepository),
        Provider<UsosRepository>.value(value: usosRepository),
        Provider<HistorialUsoRepository>.value(value: historialUsoRepository),
        Provider<IncidenciasRepository>.value(value: incidenciasRepository),
        Provider<SupervisionRepository>.value(value: supervisionRepository),
        Provider<EstadisticasRepository>.value(value: estadisticasRepository),
        Provider<ExportacionRepository>.value(value: exportacionRepository),
        Provider<CompartirArchivo>.value(value: compartirArchivo),
        Provider<ColaUsosPendientesRepository>.value(value: colaUsosPendientes),
        // HU-AL-04: el aviso de un uso cerrado actualiza la tarjeta del alumno.
        ChangeNotifierProvider<CambiosDeUso>(create: (_) => CambiosDeUso()),
        ChangeNotifierProvider<AuthProvider>(
          create: (_) {
            final auth = AuthProvider(
              loginUseCase: LoginUseCase(authRepository),
              restoreSessionUseCase: RestoreSessionUseCase(authRepository),
              cerrarSesionUseCase: CerrarSesionUseCase(authRepository),
            );
            clienteSesion?.alNoAutorizado = auth.sesionNoAutorizada;
            return auth;
          },
        ),
        // HU-AL-03: reenvía los pendientes del alumno con sesión iniciada.
        ChangeNotifierProxyProvider<AuthProvider, SincronizacionUsosProvider>(
          lazy: false,
          create: (context) => SincronizacionUsosProvider(
            sincronizarUseCase: SincronizarUsosPendientesUseCase(
              usosRepository,
              colaUsosPendientes,
              sesionDeAlumno(context.read<AuthProvider>()),
            ),
            cola: colaUsosPendientes,
          )..iniciar(),
          update: (_, auth, sincronizacion) {
            // Fuera del build: cambiarAlumno notifica a sus oyentes.
            Future.microtask(
              () => sincronizacion!.cambiarAlumno(
                sesionDeAlumno(auth)()?.usuarioId,
              ),
            );
            return sincronizacion!;
          },
        ),
        if (notificacionesRepository case final notificaciones?)
          Provider<CoordinadorPush>(
            lazy: false,
            create: (context) => CoordinadorPush(
              push: pushService,
              notificaciones: notificaciones,
              permiso: permisoNotificaciones,
              auth: context.read<AuthProvider>(),
              navegador: navegadorRaiz,
              mensajes: mensajesRaiz,
              cambiosDeUso: context.read<CambiosDeUso>(),
            )..iniciar(),
            dispose: (_, coordinador) => coordinador.dispose(),
          ),
      ],
      child: MaterialApp(
        title: 'SCEI QR',
        navigatorKey: navegadorRaiz,
        scaffoldMessengerKey: mensajesRaiz,
        debugShowCheckedModeBanner: false,
        builder: (context, child) {
          final contenido = child ?? const SizedBox.shrink();
          // HU-GEN-02: inactividad y vencimiento del token.
          final vigilado = VigilanteSesion(
            auth: context.read<AuthProvider>(),
            registro: registroActividad,
            child: contenido,
          );
          // Issue #35: banner "DEV" solo en ambientes con mostrarBanner.
          if (!ambienteApp.mostrarBanner) return vigilado;
          return Banner(
            message: ambienteApp.textoBanner,
            location: BannerLocation.topEnd,
            color: ambienteApp.color,
            textDirection: TextDirection.ltr,
            layoutDirection: TextDirection.ltr,
            child: vigilado,
          );
        },
        theme: ThemeData(
          colorScheme: esquema,
          useMaterial3: true,
          // Solo estilo de componentes; la paleta sigue saliendo de la semilla.
          appBarTheme: AppBarTheme(
            backgroundColor: esquema.surfaceContainer,
            centerTitle: false,
          ),
          cardTheme: CardThemeData(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          listTileTheme: ListTileThemeData(iconColor: esquema.primary),
        ),
        initialRoute: '/',
        routes: {
          '/': (_) => const SplashScreen(),
          '/login': (_) => const LoginScreen(),
          // Home único: el ruteo por rol lo decide HomeScreen (HU-GEN-01).
          '/home': (_) => const HomeScreen(),
        },
      ),
    );
  }
}
