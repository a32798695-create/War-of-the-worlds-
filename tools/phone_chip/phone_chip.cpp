// A Vulkan layer that makes the driver of a computer behave like an ordinary phone's
// graphics chip, so that faults which only show on phones show here:
//
//   half    everything a shader marks mediump or lowp is rounded to 16 bits, as Adreno and
//           Mali chips do. A computer ignores those words and calculates exactly.
//   limits  the name, version, sizes, features, extensions and picture formats of a phone.
//   tiles   what a render pass does not ask to load or to keep is lost, because phones
//           draw in tiles. It turns magenta (and depth to the nearest) instead of
//           staying there by luck.
//
// PHONE_CHIP=half,limits,tiles chooses, PHONE_CHIP_NAME="Mali-G57 MC2" names the chip.
// Built and switched on by tools/phone_chip/run.sh.
#include <spirv-tools/libspirv.h>
#include <vulkan/vulkan.h>
#include <vulkan/vk_layer.h>

#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <set>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#define EXPORT extern "C" __attribute__((visibility("default")))

static std::mutex guard;
static VkInstance instance;
static PFN_vkGetInstanceProcAddr next_instance;
static PFN_vkGetDeviceProcAddr next_device;

static bool wants(const char *part) {
	static const char *list = getenv("PHONE_CHIP");
	return !list || strstr(list, part);
}

static const char *chip_name() {
	const char *name = getenv("PHONE_CHIP_NAME");
	return name ? name : "Adreno (TM) 619";
}

static void say(const char *form, ...) {
	va_list args;
	va_start(args, form);
	fputs("PHONE_CHIP ", stderr);
	vfprintf(stderr, form, args);
	fputc('\n', stderr);
	va_end(args);
}

template <class F>
static F below(const char *name) {
	return reinterpret_cast<F>(next_instance(instance, name));
}

// ---- half: round what is marked RelaxedPrecision to 16 bits ----------------------------

struct Rounding {
	std::vector<uint32_t> out;
	std::unordered_set<uint32_t> relaxed; // results the shader is happy to have in 16 bits
	std::unordered_set<uint32_t> floats; // types: a 32 bit float or a vector of them
	std::unordered_map<uint32_t, uint32_t> rounded; // result -> its rounded copy
	std::vector<uint32_t> waiting; // copies of phi results, to go behind the last phi
	uint32_t bound = 0;
	bool in_function = false;
};

enum { OP_TYPE_FLOAT = 22, OP_TYPE_VECTOR = 23, OP_FUNCTION = 54, OP_FUNCTION_PARAMETER = 55, OP_FUNCTION_END = 56, OP_DECORATE = 71, OP_QUANTIZE = 116, OP_PHI = 245 };

static spv_result_t find(void *user, const spv_parsed_instruction_t *i) {
	Rounding &r = *static_cast<Rounding *>(user);
	switch (i->opcode) {
		case OP_DECORATE:
			if (i->words[2] == 0) {
				r.relaxed.insert(i->words[1]);
			}
			return SPV_SUCCESS;
		case OP_TYPE_FLOAT:
			if (i->words[2] == 32) {
				r.floats.insert(i->words[1]);
			}
			return SPV_SUCCESS;
		case OP_TYPE_VECTOR:
			if (r.floats.count(i->words[2])) {
				r.floats.insert(i->words[1]);
			}
			return SPV_SUCCESS;
		case OP_FUNCTION:
			r.in_function = true;
			return SPV_SUCCESS;
		case OP_FUNCTION_PARAMETER:
			return SPV_SUCCESS;
		default:
			if (r.in_function && i->result_id && i->type_id && r.relaxed.count(i->result_id) && r.floats.count(i->type_id)) {
				r.rounded[i->result_id] = r.bound++;
			}
			return SPV_SUCCESS;
	}
}

static spv_result_t put(void *user, const spv_parsed_instruction_t *i) {
	Rounding &r = *static_cast<Rounding *>(user);
	if (i->opcode != OP_PHI && !r.waiting.empty()) {
		r.out.insert(r.out.end(), r.waiting.begin(), r.waiting.end());
		r.waiting.clear();
	}
	if (i->opcode == OP_FUNCTION) {
		r.in_function = true;
	}
	const size_t at = r.out.size();
	r.out.insert(r.out.end(), i->words, i->words + i->num_words);
	if (!r.in_function) {
		return SPV_SUCCESS;
	}
	for (int k = 0; k < i->num_operands; k++) {
		if (i->operands[k].type == SPV_OPERAND_TYPE_ID) {
			auto copy = r.rounded.find(i->words[i->operands[k].offset]);
			if (copy != r.rounded.end()) {
				r.out[at + i->operands[k].offset] = copy->second;
			}
		}
	}
	auto own = i->result_id ? r.rounded.find(i->result_id) : r.rounded.end();
	if (own != r.rounded.end()) {
		const uint32_t copy[4] = { (4u << 16) | OP_QUANTIZE, i->type_id, own->second, i->result_id };
		std::vector<uint32_t> &where = i->opcode == OP_PHI ? r.waiting : r.out;
		where.insert(where.end(), copy, copy + 4);
	}
	return SPV_SUCCESS;
}

static PFN_vkCreateShaderModule create_module;
static unsigned modules, modules_rounded, values_rounded;

static VKAPI_ATTR VkResult VKAPI_CALL CreateShaderModule(VkDevice d, const VkShaderModuleCreateInfo *ci, const VkAllocationCallbacks *a, VkShaderModule *m) {
	modules++;
	if (!wants("half")) {
		return create_module(d, ci, a, m);
	}
	Rounding r;
	const size_t words = ci->codeSize / 4;
	r.bound = ci->pCode[3];
	spv_context context = spvContextCreate(SPV_ENV_UNIVERSAL_1_6);
	bool ok = spvBinaryParse(context, &r, ci->pCode, words, nullptr, find, nullptr) == SPV_SUCCESS;
	if (ok && !r.rounded.empty()) {
		r.in_function = false;
		r.out.assign(ci->pCode, ci->pCode + 5);
		r.out[3] = r.bound;
		ok = spvBinaryParse(context, &r, ci->pCode, words, nullptr, put, nullptr) == SPV_SUCCESS;
	}
	spvContextDestroy(context);
	if (!ok) {
		say("half: could not read a shader of %zu words", words);
	}
	if (!ok || r.rounded.empty()) {
		return create_module(d, ci, a, m);
	}
	modules_rounded++;
	values_rounded += r.rounded.size();
	VkShaderModuleCreateInfo changed = *ci;
	changed.codeSize = r.out.size() * 4;
	changed.pCode = r.out.data();
	return create_module(d, &changed, a, m);
}

// ---- limits: what an ordinary phone can do ---------------------------------------------

static void shrink(VkPhysicalDeviceProperties *p) {
	if (!wants("limits")) {
		return;
	}
	const bool mali = strstr(chip_name(), "Mali");
	p->apiVersion = VK_MAKE_API_VERSION(0, 1, 1, 177);
	p->vendorID = mali ? 0x13B5 : 0x5143;
	p->deviceID = mali ? 0x90910010 : 0x06010900;
	p->driverVersion = mali ? VK_MAKE_API_VERSION(0, 32, 1, 0) : VK_MAKE_API_VERSION(0, 512, 502, 0);
	p->deviceType = VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU;
	snprintf(p->deviceName, sizeof(p->deviceName), "%s", chip_name());
	VkPhysicalDeviceLimits &l = p->limits;
#define MOST(what, value) \
	if (l.what > (value)) { \
		l.what = (value); \
	}
	MOST(maxImageDimension1D, 8192);
	MOST(maxImageDimension2D, 8192);
	MOST(maxImageDimension3D, 512);
	MOST(maxImageDimensionCube, 8192);
	MOST(maxImageArrayLayers, 256);
	MOST(maxTexelBufferElements, 65536);
	MOST(maxUniformBufferRange, 65536);
	MOST(maxStorageBufferRange, 134217728);
	MOST(maxPushConstantsSize, 128);
	MOST(maxMemoryAllocationCount, 4096);
	MOST(maxSamplerAllocationCount, 4000);
	MOST(maxBoundDescriptorSets, 4);
	MOST(maxPerStageDescriptorSamplers, 16);
	MOST(maxPerStageDescriptorUniformBuffers, 14);
	MOST(maxPerStageDescriptorStorageBuffers, 24);
	MOST(maxPerStageDescriptorSampledImages, 128);
	MOST(maxPerStageDescriptorStorageImages, 8);
	MOST(maxPerStageDescriptorInputAttachments, 4);
	MOST(maxPerStageResources, 158);
	MOST(maxDescriptorSetSamplers, 96);
	MOST(maxDescriptorSetUniformBuffers, 84);
	MOST(maxDescriptorSetUniformBuffersDynamic, 8);
	MOST(maxDescriptorSetStorageBuffers, 144);
	MOST(maxDescriptorSetStorageBuffersDynamic, 4);
	MOST(maxDescriptorSetSampledImages, 768);
	MOST(maxDescriptorSetStorageImages, 24);
	MOST(maxDescriptorSetInputAttachments, 4);
	MOST(maxVertexInputAttributes, 16);
	MOST(maxVertexInputBindings, 16);
	MOST(maxVertexInputAttributeOffset, 2047);
	MOST(maxVertexInputBindingStride, 2048);
	MOST(maxVertexOutputComponents, 124);
	MOST(maxFragmentInputComponents, 112);
	MOST(maxFragmentOutputAttachments, 4);
	MOST(maxFragmentDualSrcAttachments, 0);
	MOST(maxFragmentCombinedOutputResources, 72);
	MOST(maxColorAttachments, 4);
	MOST(maxComputeSharedMemorySize, 32768);
	MOST(maxComputeWorkGroupInvocations, 384);
	for (int k = 0; k < 3; k++) {
		MOST(maxComputeWorkGroupSize[k], 384);
	}
	MOST(maxDrawIndirectCount, 1);
	MOST(maxSamplerLodBias, 15.0f);
	MOST(maxSamplerAnisotropy, 16.0f);
	MOST(maxViewports, 1);
	MOST(maxViewportDimensions[0], 8192);
	MOST(maxViewportDimensions[1], 8192);
	MOST(maxFramebufferWidth, 8192);
	MOST(maxFramebufferHeight, 8192);
	MOST(maxFramebufferLayers, 256);
	MOST(maxClipDistances, 0);
	MOST(maxCullDistances, 0);
	MOST(maxCombinedClipAndCullDistances, 0);
	l.minUniformBufferOffsetAlignment = 256;
	l.minStorageBufferOffsetAlignment = 256;
	l.minTexelBufferOffsetAlignment = 256;
}

static void shrink(VkPhysicalDeviceFeatures *f) {
	if (!wants("limits")) {
		return;
	}
	f->geometryShader = f->tessellationShader = f->dualSrcBlend = f->logicOp = VK_FALSE;
	f->multiDrawIndirect = f->depthClamp = f->fillModeNonSolid = f->depthBounds = VK_FALSE;
	f->wideLines = f->alphaToOne = f->multiViewport = f->textureCompressionBC = VK_FALSE;
	f->pipelineStatisticsQuery = f->vertexPipelineStoresAndAtomics = VK_FALSE;
	f->shaderTessellationAndGeometryPointSize = f->shaderStorageImageMultisample = VK_FALSE;
	f->shaderStorageImageReadWithoutFormat = f->shaderClipDistance = f->shaderCullDistance = VK_FALSE;
	f->shaderFloat64 = f->shaderResourceResidency = f->shaderResourceMinLod = VK_FALSE;
	f->sparseBinding = f->sparseResidencyBuffer = f->sparseResidencyImage2D = f->sparseResidencyImage3D = VK_FALSE;
	f->sparseResidency2Samples = f->sparseResidency4Samples = f->sparseResidency8Samples = VK_FALSE;
	f->sparseResidency16Samples = f->sparseResidencyAliased = f->variableMultisampleRate = VK_FALSE;
}

static bool is_block(VkFormat f) {
	return f >= VK_FORMAT_BC1_RGB_UNORM_BLOCK && f <= VK_FORMAT_BC7_SRGB_BLOCK;
}

static void shrink(VkFormat f, VkFormatProperties *p) {
	if (!wants("limits")) {
		return;
	}
	const VkFormatFeatureFlags smooth = VK_FORMAT_FEATURE_SAMPLED_IMAGE_FILTER_LINEAR_BIT | VK_FORMAT_FEATURE_COLOR_ATTACHMENT_BLEND_BIT;
	switch (f) {
		case VK_FORMAT_R32_SFLOAT:
		case VK_FORMAT_R32G32_SFLOAT:
		case VK_FORMAT_R32G32B32_SFLOAT:
		case VK_FORMAT_R32G32B32A32_SFLOAT:
			p->optimalTilingFeatures &= ~smooth;
			p->linearTilingFeatures &= ~smooth;
			break;
		case VK_FORMAT_R16_UNORM:
		case VK_FORMAT_R16_SNORM:
		case VK_FORMAT_R16G16_UNORM:
		case VK_FORMAT_R16G16_SNORM:
		case VK_FORMAT_R16G16B16A16_UNORM:
		case VK_FORMAT_R16G16B16A16_SNORM:
		case VK_FORMAT_R8G8B8_UNORM:
		case VK_FORMAT_R8G8B8_SRGB:
		case VK_FORMAT_R16G16B16_SFLOAT:
			p->optimalTilingFeatures = p->linearTilingFeatures = 0;
			break;
		default:
			if (is_block(f)) {
				p->optimalTilingFeatures = p->linearTilingFeatures = p->bufferFeatures = 0;
				std::lock_guard<std::mutex> hold(guard);
				static std::set<int> told;
				if (told.insert(f).second) {
					say("limits: asked for the computer picture format %d, which no phone has", int(f));
				}
			}
	}
}

static VKAPI_ATTR void VKAPI_CALL GetPhysicalDeviceProperties(VkPhysicalDevice d, VkPhysicalDeviceProperties *p) {
	below<PFN_vkGetPhysicalDeviceProperties>("vkGetPhysicalDeviceProperties")(d, p);
	shrink(p);
}

static VKAPI_ATTR void VKAPI_CALL GetPhysicalDeviceProperties2(VkPhysicalDevice d, VkPhysicalDeviceProperties2 *p) {
	below<PFN_vkGetPhysicalDeviceProperties2>("vkGetPhysicalDeviceProperties2")(d, p);
	shrink(&p->properties);
}

static VKAPI_ATTR void VKAPI_CALL GetPhysicalDeviceFeatures(VkPhysicalDevice d, VkPhysicalDeviceFeatures *f) {
	below<PFN_vkGetPhysicalDeviceFeatures>("vkGetPhysicalDeviceFeatures")(d, f);
	shrink(f);
}

static VKAPI_ATTR void VKAPI_CALL GetPhysicalDeviceFeatures2(VkPhysicalDevice d, VkPhysicalDeviceFeatures2 *f) {
	below<PFN_vkGetPhysicalDeviceFeatures2>("vkGetPhysicalDeviceFeatures2")(d, f);
	shrink(&f->features);
}

static VKAPI_ATTR void VKAPI_CALL GetPhysicalDeviceFormatProperties(VkPhysicalDevice d, VkFormat f, VkFormatProperties *p) {
	below<PFN_vkGetPhysicalDeviceFormatProperties>("vkGetPhysicalDeviceFormatProperties")(d, f, p);
	shrink(f, p);
}

static VKAPI_ATTR void VKAPI_CALL GetPhysicalDeviceFormatProperties2(VkPhysicalDevice d, VkFormat f, VkFormatProperties2 *p) {
	below<PFN_vkGetPhysicalDeviceFormatProperties2>("vkGetPhysicalDeviceFormatProperties2")(d, f, p);
	shrink(f, &p->formatProperties);
}

static VKAPI_ATTR VkResult VKAPI_CALL EnumerateDeviceExtensionProperties(VkPhysicalDevice d, const char *layer, uint32_t *count, VkExtensionProperties *out) {
	static const std::set<std::string> on_phones = { "VK_KHR_swapchain", "VK_KHR_maintenance1", "VK_KHR_maintenance2", "VK_KHR_maintenance3",
		"VK_KHR_multiview", "VK_KHR_16bit_storage", "VK_KHR_8bit_storage", "VK_KHR_storage_buffer_storage_class", "VK_KHR_shader_float16_int8",
		"VK_KHR_create_renderpass2", "VK_KHR_image_format_list", "VK_KHR_imageless_framebuffer", "VK_KHR_driver_properties",
		"VK_KHR_dedicated_allocation", "VK_KHR_get_memory_requirements2", "VK_KHR_bind_memory2", "VK_KHR_descriptor_update_template",
		"VK_KHR_timeline_semaphore", "VK_KHR_variable_pointers", "VK_KHR_shader_draw_parameters", "VK_KHR_relaxed_block_layout",
		"VK_KHR_uniform_buffer_standard_layout", "VK_KHR_vulkan_memory_model", "VK_KHR_depth_stencil_resolve", "VK_KHR_separate_depth_stencil_layouts",
		"VK_KHR_shader_float_controls", "VK_KHR_shader_subgroup_extended_types", "VK_KHR_sampler_mirror_clamp_to_edge", "VK_KHR_draw_indirect_count",
		"VK_KHR_device_group", "VK_KHR_incremental_present", "VK_EXT_host_query_reset", "VK_EXT_scalar_block_layout",
		"VK_EXT_index_type_uint8", "VK_EXT_line_rasterization", "VK_EXT_separate_stencil_usage", "VK_EXT_subgroup_size_control",
		"VK_EXT_vertex_attribute_divisor", "VK_EXT_transform_feedback", "VK_EXT_texel_buffer_alignment" };
	auto ask = below<PFN_vkEnumerateDeviceExtensionProperties>("vkEnumerateDeviceExtensionProperties");
	if (layer || !wants("limits")) {
		return ask(d, layer, count, out);
	}
	uint32_t n = 0;
	VkResult result = ask(d, nullptr, &n, nullptr);
	if (result != VK_SUCCESS) {
		return result;
	}
	std::vector<VkExtensionProperties> all(n), some;
	ask(d, nullptr, &n, all.data());
	for (const VkExtensionProperties &e : all) {
		if (on_phones.count(e.extensionName)) {
			some.push_back(e);
		}
	}
	if (!out) {
		*count = some.size();
		return VK_SUCCESS;
	}
	const uint32_t room = *count;
	*count = room < some.size() ? room : some.size();
	memcpy(out, some.data(), *count * sizeof(VkExtensionProperties));
	return room < some.size() ? VK_INCOMPLETE : VK_SUCCESS;
}

// ---- tiles: what a pass does not load or keep is gone ----------------------------------

struct Pass {
	std::vector<VkFormat> formats;
	std::vector<bool> not_loaded; // the attachment holds rubbish when the pass begins
	std::vector<bool> not_kept; // and when it ends
	std::vector<uint32_t> last_colors; // attachments of the last subpass, in order
	std::string text; // what it does with each attachment, for PHONE_CHIP_TRACE
	uint32_t last_depth = VK_ATTACHMENT_UNUSED;
};

struct Running {
	const Pass *pass = nullptr;
	VkRect2D area = {};
	uint32_t layers = 1;
	bool own_commands = true;
};

static std::unordered_map<VkRenderPass, Pass> passes;
static std::unordered_map<VkFramebuffer, uint32_t> layers_of;
static std::unordered_map<VkCommandBuffer, Running> running;
static PFN_vkCreateRenderPass create_pass;
static PFN_vkCreateRenderPass2KHR create_pass2;
static PFN_vkCreateFramebuffer create_framebuffer;
static PFN_vkCmdBeginRenderPass begin_pass;
static PFN_vkCmdNextSubpass next_subpass;
static PFN_vkCmdEndRenderPass end_pass;
static PFN_vkCmdClearAttachments clear_attachments;

static bool has_depth(VkFormat f) {
	return f >= VK_FORMAT_D16_UNORM && f <= VK_FORMAT_D32_SFLOAT_S8_UINT;
}

static bool has_stencil(VkFormat f) {
	return f >= VK_FORMAT_S8_UINT && f <= VK_FORMAT_D32_SFLOAT_S8_UINT;
}

static VkClearValue rubbish(VkFormat f) {
	VkClearValue v = {};
	if (has_depth(f) || has_stencil(f)) {
		v.depthStencil = { 1.0f, 0xAA }; // the engine's nearest: hides whatever trusts it
	} else {
		v.color = { { 1.0f, 0.0f, 1.0f, 1.0f } };
	}
	return v;
}

template <class A>
static void note(Pass &pass, A &a) {
	const bool color = !has_depth(a.format) && !has_stencil(a.format);
	bool lost = false;
	if ((color || has_depth(a.format)) && a.loadOp == VK_ATTACHMENT_LOAD_OP_DONT_CARE) {
		a.loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR;
		lost = true;
	}
	static const char *loads[] = { "loads", "clears", "forgets" };
	static const char *stores[] = { "keeps", "drops" };
	char text[80];
	snprintf(text, sizeof(text), " [format %d x%d %s %s]", int(a.format), int(a.samples), lost ? "forgets" : loads[a.loadOp % 3], stores[a.storeOp % 2]);
	pass.text += text;
	pass.formats.push_back(a.format);
	pass.not_loaded.push_back(lost);
	// Several samples a pixel are merged after the last drawing: wiping them would wipe the result.
	pass.not_kept.push_back((color || has_depth(a.format)) && a.storeOp == VK_ATTACHMENT_STORE_OP_DONT_CARE && a.samples == VK_SAMPLE_COUNT_1_BIT);
}

template <class S>
static void note_last(Pass &pass, const S &s) {
	for (uint32_t k = 0; k < s.colorAttachmentCount; k++) {
		pass.last_colors.push_back(s.pColorAttachments[k].attachment);
	}
	if (s.pDepthStencilAttachment) {
		pass.last_depth = s.pDepthStencilAttachment->attachment;
	}
}

template <class I, class A, class F>
static VkResult create_any(VkDevice d, const I *ci, const VkAllocationCallbacks *a, VkRenderPass *out, F create, const A *) {
	if (!wants("tiles")) {
		return create(d, ci, a, out);
	}
	std::vector<A> attachments(ci->pAttachments, ci->pAttachments + ci->attachmentCount);
	Pass pass;
	for (A &at : attachments) {
		note(pass, at);
	}
	note_last(pass, ci->pSubpasses[ci->subpassCount - 1]);
	I changed = *ci;
	changed.pAttachments = attachments.data();
	VkResult result = create(d, &changed, a, out);
	if (result == VK_SUCCESS) {
		std::lock_guard<std::mutex> hold(guard);
		passes[*out] = pass;
	}
	return result;
}

static VKAPI_ATTR VkResult VKAPI_CALL CreateRenderPass(VkDevice d, const VkRenderPassCreateInfo *ci, const VkAllocationCallbacks *a, VkRenderPass *out) {
	return create_any(d, ci, a, out, create_pass, ci->pAttachments);
}

static VKAPI_ATTR VkResult VKAPI_CALL CreateRenderPass2(VkDevice d, const VkRenderPassCreateInfo2 *ci, const VkAllocationCallbacks *a, VkRenderPass *out) {
	return create_any(d, ci, a, out, create_pass2, ci->pAttachments);
}

static VKAPI_ATTR VkResult VKAPI_CALL CreateFramebuffer(VkDevice d, const VkFramebufferCreateInfo *ci, const VkAllocationCallbacks *a, VkFramebuffer *out) {
	VkResult result = create_framebuffer(d, ci, a, out);
	std::lock_guard<std::mutex> hold(guard);
	layers_of[*out] = ci->layers;
	return result;
}

static unsigned passes_begun, rubbish_loaded, rubbish_kept;

static VKAPI_ATTR void VKAPI_CALL CmdBeginRenderPass(VkCommandBuffer c, const VkRenderPassBeginInfo *bi, VkSubpassContents contents) {
	std::unique_lock<std::mutex> hold(guard);
	auto found = passes.find(bi->renderPass);
	if (found == passes.end()) {
		hold.unlock();
		begin_pass(c, bi, contents);
		return;
	}
	const Pass &pass = found->second;
	running[c] = { &pass, bi->renderArea, layers_of[bi->framebuffer], contents == VK_SUBPASS_CONTENTS_INLINE };
	std::vector<VkClearValue> values(pass.formats.size());
	passes_begun++;
	static const char *trace = getenv("PHONE_CHIP_TRACE");
	if (trace && passes_begun % 1000 < unsigned(atoi(trace))) {
		say("pass %u: %ux%u +%d+%d, %u layers, %s%s", passes_begun, bi->renderArea.extent.width, bi->renderArea.extent.height, bi->renderArea.offset.x,
				bi->renderArea.offset.y, layers_of[bi->framebuffer], contents == VK_SUBPASS_CONTENTS_INLINE ? "inline" : "secondary", pass.text.c_str());
	}
	for (size_t k = 0; k < values.size(); k++) {
		if (pass.not_loaded[k]) {
			values[k] = rubbish(pass.formats[k]);
			rubbish_loaded++;
		} else if (k < bi->clearValueCount) {
			values[k] = bi->pClearValues[k];
		}
	}
	hold.unlock();
	VkRenderPassBeginInfo changed = *bi;
	changed.clearValueCount = values.size();
	changed.pClearValues = values.data();
	begin_pass(c, &changed, contents);
}

static VKAPI_ATTR void VKAPI_CALL CmdNextSubpass(VkCommandBuffer c, VkSubpassContents contents) {
	{
		std::lock_guard<std::mutex> hold(guard);
		running[c].own_commands = contents == VK_SUBPASS_CONTENTS_INLINE;
	}
	next_subpass(c, contents);
}

static VKAPI_ATTR void VKAPI_CALL CmdEndRenderPass(VkCommandBuffer c) {
	std::vector<VkClearAttachment> gone;
	VkClearRect where = {};
	{
		std::lock_guard<std::mutex> hold(guard);
		Running &now = running[c];
		if (now.pass && now.own_commands) {
			const Pass &pass = *now.pass;
			where = { now.area, 0, now.layers };
			for (size_t k = 0; k < pass.last_colors.size(); k++) {
				const uint32_t a = pass.last_colors[k];
				if (a != VK_ATTACHMENT_UNUSED && pass.not_kept[a]) {
					gone.push_back({ VK_IMAGE_ASPECT_COLOR_BIT, uint32_t(k), rubbish(pass.formats[a]) });
				}
			}
			const uint32_t a = pass.last_depth;
			if (a != VK_ATTACHMENT_UNUSED && pass.not_kept[a] && has_depth(pass.formats[a])) {
				gone.push_back({ VK_IMAGE_ASPECT_DEPTH_BIT, 0, rubbish(pass.formats[a]) });
			}
			rubbish_kept += gone.size();
		}
		now.pass = nullptr;
	}
	if (!gone.empty() && where.rect.extent.width && where.rect.extent.height) {
		clear_attachments(c, gone.size(), gone.data(), 1, &where);
	}
	end_pass(c);
}

// ---- the layer itself -------------------------------------------------------------------

static VKAPI_ATTR VkResult VKAPI_CALL CreateInstance(const VkInstanceCreateInfo *ci, const VkAllocationCallbacks *a, VkInstance *out) {
	auto *link = (VkLayerInstanceCreateInfo *)ci->pNext;
	while (link && !(link->sType == VK_STRUCTURE_TYPE_LOADER_INSTANCE_CREATE_INFO && link->function == VK_LAYER_LINK_INFO)) {
		link = (VkLayerInstanceCreateInfo *)link->pNext;
	}
	if (!link) {
		return VK_ERROR_INITIALIZATION_FAILED;
	}
	next_instance = link->u.pLayerInfo->pfnNextGetInstanceProcAddr;
	link->u.pLayerInfo = link->u.pLayerInfo->pNext;
	VkResult result = reinterpret_cast<PFN_vkCreateInstance>(next_instance(nullptr, "vkCreateInstance"))(ci, a, out);
	if (result == VK_SUCCESS) {
		instance = *out;
	}
	return result;
}

static void sum_up() {
	say("%s, half: %u of %u shaders, %u values rounded; tiles: %u passes, %u pictures not loaded, %u not kept", chip_name(), modules_rounded, modules,
			values_rounded, passes_begun, rubbish_loaded, rubbish_kept);
}

static VKAPI_ATTR VkResult VKAPI_CALL CreateDevice(VkPhysicalDevice p, const VkDeviceCreateInfo *ci, const VkAllocationCallbacks *a, VkDevice *out) {
	auto *link = (VkLayerDeviceCreateInfo *)ci->pNext;
	while (link && !(link->sType == VK_STRUCTURE_TYPE_LOADER_DEVICE_CREATE_INFO && link->function == VK_LAYER_LINK_INFO)) {
		link = (VkLayerDeviceCreateInfo *)link->pNext;
	}
	if (!link) {
		return VK_ERROR_INITIALIZATION_FAILED;
	}
	auto next = link->u.pLayerInfo->pfnNextGetInstanceProcAddr;
	next_device = link->u.pLayerInfo->pfnNextGetDeviceProcAddr;
	link->u.pLayerInfo = link->u.pLayerInfo->pNext;
	VkResult result = reinterpret_cast<PFN_vkCreateDevice>(next(instance, "vkCreateDevice"))(p, ci, a, out);
	if (result != VK_SUCCESS) {
		return result;
	}
#define FETCH(slot, name) slot = reinterpret_cast<decltype(slot)>(next_device(*out, name))
	FETCH(create_module, "vkCreateShaderModule");
	FETCH(create_pass, "vkCreateRenderPass");
	FETCH(create_pass2, "vkCreateRenderPass2KHR");
	if (!create_pass2) {
		FETCH(create_pass2, "vkCreateRenderPass2");
	}
	FETCH(create_framebuffer, "vkCreateFramebuffer");
	FETCH(begin_pass, "vkCmdBeginRenderPass");
	FETCH(next_subpass, "vkCmdNextSubpass");
	FETCH(end_pass, "vkCmdEndRenderPass");
	FETCH(clear_attachments, "vkCmdClearAttachments");
	static bool told;
	if (!told) {
		told = true;
		say("%s%s%s in place, as %s", wants("half") ? "half " : "", wants("limits") ? "limits " : "", wants("tiles") ? "tiles" : "", chip_name());
		atexit(sum_up);
	}
	return result;
}

static PFN_vkVoidFunction mine(const char *name, bool of_device);

EXPORT VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL phone_GetDeviceProcAddr(VkDevice d, const char *name) {
	PFN_vkVoidFunction f = mine(name, true);
	return f ? f : next_device(d, name);
}

EXPORT VKAPI_ATTR PFN_vkVoidFunction VKAPI_CALL phone_GetInstanceProcAddr(VkInstance i, const char *name) {
	PFN_vkVoidFunction f = mine(name, false);
	return f ? f : (next_instance ? next_instance(i, name) : nullptr);
}

static PFN_vkVoidFunction mine(const char *name, bool of_device) {
#define MINE(vk, f) \
	if (!strcmp(name, vk)) { \
		return reinterpret_cast<PFN_vkVoidFunction>(f); \
	}
	MINE("vkGetDeviceProcAddr", phone_GetDeviceProcAddr);
	MINE("vkCreateShaderModule", CreateShaderModule);
	MINE("vkCreateRenderPass", CreateRenderPass);
	MINE("vkCreateRenderPass2", CreateRenderPass2);
	MINE("vkCreateRenderPass2KHR", CreateRenderPass2);
	MINE("vkCreateFramebuffer", CreateFramebuffer);
	MINE("vkCmdBeginRenderPass", CmdBeginRenderPass);
	MINE("vkCmdNextSubpass", CmdNextSubpass);
	MINE("vkCmdEndRenderPass", CmdEndRenderPass);
	if (of_device) {
		return nullptr;
	}
	MINE("vkGetInstanceProcAddr", phone_GetInstanceProcAddr);
	MINE("vkCreateInstance", CreateInstance);
	MINE("vkCreateDevice", CreateDevice);
	MINE("vkGetPhysicalDeviceProperties", GetPhysicalDeviceProperties);
	MINE("vkGetPhysicalDeviceProperties2", GetPhysicalDeviceProperties2);
	MINE("vkGetPhysicalDeviceProperties2KHR", GetPhysicalDeviceProperties2);
	MINE("vkGetPhysicalDeviceFeatures", GetPhysicalDeviceFeatures);
	MINE("vkGetPhysicalDeviceFeatures2", GetPhysicalDeviceFeatures2);
	MINE("vkGetPhysicalDeviceFeatures2KHR", GetPhysicalDeviceFeatures2);
	MINE("vkGetPhysicalDeviceFormatProperties", GetPhysicalDeviceFormatProperties);
	MINE("vkGetPhysicalDeviceFormatProperties2", GetPhysicalDeviceFormatProperties2);
	MINE("vkGetPhysicalDeviceFormatProperties2KHR", GetPhysicalDeviceFormatProperties2);
	MINE("vkEnumerateDeviceExtensionProperties", EnumerateDeviceExtensionProperties);
	return nullptr;
}

EXPORT VKAPI_ATTR VkResult VKAPI_CALL vkNegotiateLoaderLayerInterfaceVersion(VkNegotiateLayerInterface *v) {
	if (v->loaderLayerInterfaceVersion > 2) {
		v->loaderLayerInterfaceVersion = 2;
	}
	v->pfnGetInstanceProcAddr = phone_GetInstanceProcAddr;
	v->pfnGetDeviceProcAddr = phone_GetDeviceProcAddr;
	v->pfnGetPhysicalDeviceProcAddr = nullptr;
	return VK_SUCCESS;
}
