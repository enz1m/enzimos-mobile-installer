/* enz-vkprobe: does this Vulkan driver really work? Run by installer/gpu/select-driver.sh once per
 * candidate driver (VK_ICD_FILENAMES picks it). Listing a GPU is not enough: a driver can enumerate a
 * device it then can't drive (unknown chip, kernel too old, missing firmware). This creates a device,
 * compiles a compute shader, runs it on 64K invocations and checks every result.
 *
 * Prints one line and exits 0 when it worked:
 *   ok <gpu|cpu|other> <ms> <device name> | <driver name> <driver info>
 * or exits 1 with
 *   fail <stage>: <reason>
 */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <vulkan/vulkan.h>

#include "probe.spv.h" /* probe_spv[] (glslangValidator --vn probe_spv) */

#define N 65536u
#define CHECK(call, stage)                                                     \
   do {                                                                        \
      VkResult r_ = (call);                                                    \
      if (r_ != VK_SUCCESS) {                                                  \
         printf("fail %s: VkResult %d\n", stage, (int)r_); fflush(stdout);     \
         return 1;                                                             \
      }                                                                        \
   } while (0)

static double now_ms(void)
{
   struct timespec t;
   clock_gettime(CLOCK_MONOTONIC, &t);
   return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}

static uint32_t expect(uint32_t i) { return (i * 2654435761u) ^ (i << 7) ^ 0x9e3779b9u; }

int main(void)
{
   double t0 = now_ms();
   VkApplicationInfo app = {.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO,
                            .pApplicationName = "enz-vkprobe",
                            .apiVersion = VK_API_VERSION_1_1};
   VkInstanceCreateInfo ici = {.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
                               .pApplicationInfo = &app};
   VkInstance inst;
   CHECK(vkCreateInstance(&ici, NULL, &inst), "instance");

   uint32_t n = 1;
   VkPhysicalDevice pd;
   VkResult er = vkEnumeratePhysicalDevices(inst, &n, &pd);
   if ((er != VK_SUCCESS && er != VK_INCOMPLETE) || n == 0) {
      printf("fail enumerate: no device (VkResult %d)\n", (int)er);
      return 1;
   }
   VkPhysicalDeviceDriverProperties drv = {.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DRIVER_PROPERTIES};
   VkPhysicalDeviceProperties2 props = {.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PROPERTIES_2, .pNext = &drv};
   vkGetPhysicalDeviceProperties2(pd, &props);

   uint32_t qn = 0;
   vkGetPhysicalDeviceQueueFamilyProperties(pd, &qn, NULL);
   VkQueueFamilyProperties qf[16];
   if (qn > 16) qn = 16;
   vkGetPhysicalDeviceQueueFamilyProperties(pd, &qn, qf);
   uint32_t fam = UINT32_MAX;
   for (uint32_t i = 0; i < qn; i++)
      if (qf[i].queueFlags & VK_QUEUE_COMPUTE_BIT) { fam = i; break; }
   if (fam == UINT32_MAX) { printf("fail queue: no compute queue\n"); return 1; }

   float prio = 1.0f;
   VkDeviceQueueCreateInfo qci = {.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
                                  .queueFamilyIndex = fam, .queueCount = 1, .pQueuePriorities = &prio};
   VkDeviceCreateInfo dci = {.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
                             .queueCreateInfoCount = 1, .pQueueCreateInfos = &qci};
   VkDevice dev;
   CHECK(vkCreateDevice(pd, &dci, NULL, &dev), "device");
   VkQueue q;
   vkGetDeviceQueue(dev, fam, 0, &q);

   /* a host-visible storage buffer */
   VkBufferCreateInfo bci = {.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = N * 4,
                             .usage = VK_BUFFER_USAGE_STORAGE_BUFFER_BIT};
   VkBuffer buf;
   CHECK(vkCreateBuffer(dev, &bci, NULL, &buf), "buffer");
   VkMemoryRequirements mr;
   vkGetBufferMemoryRequirements(dev, buf, &mr);
   VkPhysicalDeviceMemoryProperties mp;
   vkGetPhysicalDeviceMemoryProperties(pd, &mp);
   uint32_t mt = UINT32_MAX;
   VkMemoryPropertyFlags want = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
   for (uint32_t i = 0; i < mp.memoryTypeCount; i++)
      if ((mr.memoryTypeBits & (1u << i)) && (mp.memoryTypes[i].propertyFlags & want) == want) { mt = i; break; }
   if (mt == UINT32_MAX) { printf("fail memory: no host-visible coherent memory\n"); return 1; }
   VkMemoryAllocateInfo mai = {.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
                               .allocationSize = mr.size, .memoryTypeIndex = mt};
   VkDeviceMemory mem;
   CHECK(vkAllocateMemory(dev, &mai, NULL, &mem), "allocate");
   CHECK(vkBindBufferMemory(dev, buf, mem, 0), "bind");
   uint32_t *p;
   CHECK(vkMapMemory(dev, mem, 0, N * 4, 0, (void **)&p), "map");
   memset(p, 0, N * 4);

   /* the shader and its pipeline (the driver's compiler at work) */
   VkShaderModuleCreateInfo smi = {.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
                                   .codeSize = sizeof(probe_spv), .pCode = probe_spv};
   VkShaderModule sm;
   CHECK(vkCreateShaderModule(dev, &smi, NULL, &sm), "shader module");
   VkDescriptorSetLayoutBinding b = {.binding = 0, .descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
                                     .descriptorCount = 1, .stageFlags = VK_SHADER_STAGE_COMPUTE_BIT};
   VkDescriptorSetLayoutCreateInfo dli = {.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
                                          .bindingCount = 1, .pBindings = &b};
   VkDescriptorSetLayout dl;
   CHECK(vkCreateDescriptorSetLayout(dev, &dli, NULL, &dl), "set layout");
   VkPipelineLayoutCreateInfo pli = {.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
                                     .setLayoutCount = 1, .pSetLayouts = &dl};
   VkPipelineLayout pl;
   CHECK(vkCreatePipelineLayout(dev, &pli, NULL, &pl), "pipeline layout");
   VkComputePipelineCreateInfo cpi = {
      .sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO,
      .stage = {.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
                .stage = VK_SHADER_STAGE_COMPUTE_BIT, .module = sm, .pName = "main"},
      .layout = pl};
   VkPipeline pipe;
   CHECK(vkCreateComputePipelines(dev, VK_NULL_HANDLE, 1, &cpi, NULL, &pipe), "pipeline (shader compile)");

   VkDescriptorPoolSize ps = {.type = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 1};
   VkDescriptorPoolCreateInfo dpi = {.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO,
                                     .maxSets = 1, .poolSizeCount = 1, .pPoolSizes = &ps};
   VkDescriptorPool dp;
   CHECK(vkCreateDescriptorPool(dev, &dpi, NULL, &dp), "descriptor pool");
   VkDescriptorSetAllocateInfo dsa = {.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO,
                                      .descriptorPool = dp, .descriptorSetCount = 1, .pSetLayouts = &dl};
   VkDescriptorSet ds;
   CHECK(vkAllocateDescriptorSets(dev, &dsa, &ds), "descriptor set");
   VkDescriptorBufferInfo dbi = {.buffer = buf, .range = VK_WHOLE_SIZE};
   VkWriteDescriptorSet w = {.sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = ds,
                             .descriptorCount = 1, .descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
                             .pBufferInfo = &dbi};
   vkUpdateDescriptorSets(dev, 1, &w, 0, NULL);

   /* record, submit, wait (with a deadline: a hung GPU fails, it doesn't block the install) */
   VkCommandPoolCreateInfo cpci = {.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = fam};
   VkCommandPool cp;
   CHECK(vkCreateCommandPool(dev, &cpci, NULL, &cp), "command pool");
   VkCommandBufferAllocateInfo cba = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
                                      .commandPool = cp, .level = VK_COMMAND_BUFFER_LEVEL_PRIMARY,
                                      .commandBufferCount = 1};
   VkCommandBuffer cb;
   CHECK(vkAllocateCommandBuffers(dev, &cba, &cb), "command buffer");
   VkCommandBufferBeginInfo cbi = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
                                   .flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT};
   CHECK(vkBeginCommandBuffer(cb, &cbi), "begin");
   vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, pipe);
   vkCmdBindDescriptorSets(cb, VK_PIPELINE_BIND_POINT_COMPUTE, pl, 0, 1, &ds, 0, NULL);
   vkCmdDispatch(cb, N / 64, 1, 1);
   VkMemoryBarrier mb = {.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER,
                         .srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT, .dstAccessMask = VK_ACCESS_HOST_READ_BIT};
   vkCmdPipelineBarrier(cb, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_HOST_BIT, 0, 1, &mb,
                        0, NULL, 0, NULL);
   CHECK(vkEndCommandBuffer(cb), "end");
   VkFenceCreateInfo fci = {.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
   VkFence fence;
   CHECK(vkCreateFence(dev, &fci, NULL, &fence), "fence");
   VkSubmitInfo si = {.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cb};
   CHECK(vkQueueSubmit(q, 1, &si, fence), "submit");
   VkResult wr = vkWaitForFences(dev, 1, &fence, VK_TRUE, 10ull * 1000 * 1000 * 1000);
   if (wr != VK_SUCCESS) {
      printf("fail run: %s\n", wr == VK_TIMEOUT ? "the GPU didn't finish in 10 s (hang)" : "device lost");
      return 1;
   }

   uint32_t bad = 0, first = 0;
   for (uint32_t i = 0; i < N; i++)
      if (p[i] != expect(i)) { if (!bad) first = i; bad++; }
   if (bad) {
      printf("fail results: %u of %u wrong (first at %u: 0x%08x, want 0x%08x)\n", bad, N, first, p[first],
             expect(first));
      return 1;
   }
   const char *type = props.properties.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU ? "cpu"
                      : (props.properties.deviceType == VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU ||
                         props.properties.deviceType == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) ? "gpu" : "other";
   printf("ok %s %.0f %s | %s %s\n", type, now_ms() - t0, props.properties.deviceName, drv.driverName,
          drv.driverInfo);
   fflush(stdout); /* (the verdict is out even if a driver crashes while tearing down) */
   vkDestroyDevice(dev, NULL); /* (the rest goes with the process) */
   vkDestroyInstance(inst, NULL);
   return 0;
}
