import PhotosUI
import SwiftUI

/// The camera → crop → result flow of `PhotoCaptureButtons`, as a modifier, so any button can
/// start it: set `camera` (or `library`) to true and `onPhoto` gets the cropped photo once every
/// screen has closed. Without a camera (the simulator), asking for the camera opens the library.
struct PhotoCaptureFlow: ViewModifier {
    @Binding var camera: Bool
    @Binding var library: Bool
    let onPhoto: (CroppedPhoto) -> Void

    @State private var showingCamera = false
    @State private var capturedImage: UIImage?
    @State private var libraryItem: PhotosPickerItem?
    @State private var photoToCrop: CropRequest?
    @State private var finishedPhoto: CroppedPhoto?

    func body(content: Content) -> some View {
        content
            .onChange(of: camera) { _, wanted in
                guard wanted else { return }
                camera = false
                if PhotoCaptureFlow.cameraAvailable { showingCamera = true } else { library = true }
            }
            .photosPicker(isPresented: $library, selection: $libraryItem, matching: .images)
            .onChange(of: libraryItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        photoToCrop = CropRequest(image: image)
                    }
                    libraryItem = nil
                }
            }
            .fullScreenCover(isPresented: $showingCamera, onDismiss: {
                // Hand the photo over only once the camera has fully closed, so the crop screen can open.
                if let image = capturedImage {
                    capturedImage = nil
                    photoToCrop = CropRequest(image: image)
                }
            }) {
                CameraPicker { image in capturedImage = image }
                    .ignoresSafeArea()
            }
            .background {
                // Kept on its own view so it doesn't clash with the camera's cover.
                Color.clear.fullScreenCover(item: $photoToCrop, onDismiss: {
                    if let photo = finishedPhoto {
                        finishedPhoto = nil
                        onPhoto(photo)
                    }
                }) { request in
                    PhotoCropView(image: request.image) { result in
                        finishedPhoto = result
                        photoToCrop = nil
                    }
                }
            }
    }

    static var cameraAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
}

/// Many card photos in a row: after each card is cropped the camera opens again, until the person
/// cancels. From the library any number can be picked at once (kept whole; each can be re-cropped
/// later from its board).
struct BulkCaptureFlow: ViewModifier {
    @Binding var camera: Bool
    @Binding var library: Bool
    let onPhotos: ([CroppedPhoto]) -> Void

    @State private var showingCamera = false
    @State private var capturedImage: UIImage?
    @State private var libraryItems: [PhotosPickerItem] = []
    @State private var photoToCrop: CropRequest?
    @State private var finishedPhoto: CroppedPhoto?

    func body(content: Content) -> some View {
        content
            .onChange(of: camera) { _, wanted in
                guard wanted else { return }
                camera = false
                if PhotoCaptureFlow.cameraAvailable { showingCamera = true } else { library = true }
            }
            .photosPicker(isPresented: $library, selection: $libraryItems, maxSelectionCount: nil,
                          selectionBehavior: .ordered, matching: .images)
            .onChange(of: libraryItems) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    var photos: [CroppedPhoto] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                            photos.append(CroppedPhoto(original: image))
                        }
                    }
                    libraryItems = []
                    onPhotos(photos)
                }
            }
            .fullScreenCover(isPresented: $showingCamera, onDismiss: {
                if let image = capturedImage {
                    capturedImage = nil
                    photoToCrop = CropRequest(image: image)
                }
            }) {
                CameraPicker { image in capturedImage = image }
                    .ignoresSafeArea()
            }
            .background {
                Color.clear.fullScreenCover(item: $photoToCrop, onDismiss: {
                    guard let photo = finishedPhoto else { return }   // crop cancelled: stop scanning
                    finishedPhoto = nil
                    onPhotos([photo])
                    showingCamera = true   // straight on to the next card
                }) { request in
                    PhotoCropView(image: request.image) { result in
                        finishedPhoto = result
                        photoToCrop = nil
                    }
                }
            }
    }
}

private struct CropRequest: Identifiable {
    let id = UUID()
    let image: UIImage
}

extension View {
    func photoCaptureFlow(camera: Binding<Bool>, library: Binding<Bool>,
                          onPhoto: @escaping (CroppedPhoto) -> Void) -> some View {
        modifier(PhotoCaptureFlow(camera: camera, library: library, onPhoto: onPhoto))
    }

    func bulkCaptureFlow(camera: Binding<Bool>, library: Binding<Bool>,
                         onPhotos: @escaping ([CroppedPhoto]) -> Void) -> some View {
        modifier(BulkCaptureFlow(camera: camera, library: library, onPhotos: onPhotos))
    }
}
