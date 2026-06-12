import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'model_photo.dart';
import 'supabase_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SupabaseService _supabaseService = SupabaseService();
  final ImagePicker _picker = ImagePicker();

  List<PhotoModel> _photos = [];
  List<PhotoModel> _filteredPhotos = [];

  bool _isLoading = false;
  bool _isUploading = false;
  String? _error;

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadPhotos();
    _searchController.addListener(_filterPhotos);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPhotos() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final photos = await _supabaseService.getPhotos();
      setState(() {
        _photos = photos;
        _applyFilter(); // Aplica el filtro con el texto actual
      });
    } catch (e) {
      setState(() => _error = 'Error al cargar: $e');
      _showSnackBar('Error al cargar fotos: $e', isError: true);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _applyFilter() {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) {
      _filteredPhotos = List.from(_photos);
    } else {
      _filteredPhotos = _photos.where((photo) {
        final description = photo.description?.toLowerCase() ?? '';
        return description.contains(query);
      }).toList();
    }
  }

  void _filterPhotos() {
    setState(() {
      _applyFilter();
    });
  }

  // ... (los métodos _takePhoto, _pickFromGallery, _uploadPhoto, _deletePhoto son idénticos a los tuyos, 
  // solo asegúrate de que al final llamen a _loadPhotos() en lugar de recargar sin filtrar.
  // Te los pongo completos más abajo por si quieres copiar todo de una vez)
  
  // ---- MÉTODOS DE CÁMARA Y GALERÍA (sin cambios importantes) ----
  Future<void> _takePhoto() async {
    var status = await Permission.camera.status;
    if (!status.isGranted) {
      status = await Permission.camera.request();
      if (!status.isGranted) {
        _showSnackBar('Permiso de cámara denegado', isError: true);
        return;
      }
    }
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 100,
      );
      if (photo != null) await _uploadPhoto(File(photo.path));
    } catch (e) {
      _showSnackBar('Error al tomar foto: $e', isError: true);
    }
  }

  Future<void> _pickFromGallery() async {
    var status = await Permission.photos.status;
    if (status.isPermanentlyDenied) {
      _showSnackBar('Permiso denegado permanentemente. Actívalo en Ajustes.', isError: true);
      await openAppSettings();
      return;
    }
    if (status.isDenied) status = await Permission.photos.request();
    if (!status.isGranted) {
      _showSnackBar('Permiso de galería necesario.', isError: true);
      return;
    }
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 85,
      );
      if (photo != null) await _uploadPhoto(File(photo.path));
    } catch (e) {
      _showSnackBar('Error al seleccionar foto: $e', isError: true);
    }
  }

  Future<void> _uploadPhoto(File imageFile) async {
    final TextEditingController descCtrl = TextEditingController();
    final bool? shouldUpload = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Agregar Descripción'),
        content: TextField(
          controller: descCtrl,
          decoration: const InputDecoration(hintText: 'Descripción opcional'),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Subir')),
        ],
      ),
    );
    if (shouldUpload == true) {
      setState(() => _isUploading = true);
      try {
        await _supabaseService.uploadImage(
          imageFile,
          descCtrl.text.isEmpty ? null : descCtrl.text,
        );
        _showSnackBar('Foto subida exitosamente');
        _searchController.clear();
        await _loadPhotos(); // Recarga respetando el filtro (vacío)
      } catch (e) {
        _showSnackBar('Error al subir foto: $e', isError: true);
      } finally {
        setState(() => _isUploading = false);
      }
    }
  }

  Future<void> _deletePhoto(PhotoModel photo) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar Foto'),
        content: const Text('¿Estás seguro?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await _supabaseService.deletePhoto(photo.id, photo.url);
        _showSnackBar('Foto eliminada');
        await _loadPhotos();
      } catch (e) {
        _showSnackBar('Error al eliminar foto: $e', isError: true);
      }
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: isError ? Colors.red : Colors.green),
    );
  }

  // ------------------ BUILD MEJORADO ------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Supabase Camera & Reportes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _searchController.clear();
              _loadPhotos();
            },
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Column(
            children: [
              // 1. Campo de búsqueda (ahora con fondo visible)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.2),
                      spreadRadius: 1,
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    labelText: '🔍 Buscar por descripción (tiempo real)',
                    hintText: 'Escribe una palabra clave...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => _searchController.clear(),
                          )
                        : null,
                  ),
                ),
              ),
              // 2. Botones de acción
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isUploading ? null : _takePhoto,
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('Cámara'),
                    ),
                    ElevatedButton.icon(
                      onPressed: _isUploading ? null : _pickFromGallery,
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Galería'),
                    ),
                  ],
                ),
              ),
              if (_isUploading) const LinearProgressIndicator(),
              // 3. Grid o mensajes (ocupa el resto del espacio)
              Expanded(
                child: _buildContent(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.red)),
            ElevatedButton(
              onPressed: _loadPhotos,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }
    if (_filteredPhotos.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _searchController.text.isNotEmpty ? Icons.search_off : Icons.photo_library_outlined,
              size: 64,
              color: Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              _searchController.text.isNotEmpty
                  ? 'No se encontraron resultados para "${_searchController.text}"'
                  : 'No hay fotos aún',
              style: const TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ],
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.75,
      ),
      itemCount: _filteredPhotos.length,
      itemBuilder: (context, index) => _buildPhotoCard(_filteredPhotos[index]),
    );
  }

  Widget _buildPhotoCard(PhotoModel photo) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CachedNetworkImage(
            imageUrl: photo.url,
            fit: BoxFit.cover,
            placeholder: (_, __) => const Center(child: CircularProgressIndicator()),
            errorWidget: (_, __, ___) => const Icon(Icons.error),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black.withOpacity(0.7)],
              ),
            ),
          ),
          if (photo.description != null)
            Positioned(
              bottom: 40,
              left: 8,
              right: 8,
              child: Text(
                photo.description!,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Positioned(
            bottom: 8,
            left: 8,
            child: Text(
              '${photo.createdAt.day}/${photo.createdAt.month}/${photo.createdAt.year}',
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton(
              icon: const Icon(Icons.delete, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: Colors.black54),
              onPressed: () => _deletePhoto(photo),
            ),
          ),
        ],
      ),
    );
  }
}